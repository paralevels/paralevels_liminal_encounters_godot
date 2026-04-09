extends Control

const ANDROID_BILLING_CLIENT := preload("res://addons/GodotGooglePlayBilling/BillingClient.gd")
const MAIN_MENU := "res://scenes/encounters_menu.tscn"
const PRODUCT_TYPE_INAPP := BillingClient.ProductType.INAPP
const PURCHASE_STATE_PURCHASED := BillingClient.PurchaseState.PURCHASED
const BILLING_RESPONSE_OK := BillingClient.BillingResponseCode.OK
const PURCHASES_FILE := "user://data/purchases.json"

@onready var status_label: Label = $MainContainer/MarginContainer/Status
@onready var package_list: VBoxContainer = $MainContainer/Body/PackageList
@onready var menu_button: Button = $MainContainer/Menu

var encounter_id := -1
var encounter_title := ""
var product_id := ""
var android_billing = null
var ios_iap = null
var purchase_button: Button = null
var pending_android_purchase: Dictionary = {}

func _ready():
	menu_button.pressed.connect(_on_menu_pressed)
	_load_payment_target()
	_build_payment_view()
	_start_payment_service()

func _load_payment_target() -> void:
	encounter_id = EncounterAutoloadSingleton.PAYMENT_ENCOUNTER_ID
	encounter_title = EncounterAutoloadSingleton.PAYMENT_ENCOUNTER_TITLE
	product_id = Settings.payment_product_id_for_encounter(encounter_id)

func _build_payment_view() -> void:
	for child in package_list.get_children():
		child.queue_free()

	if encounter_id < 0:
		status_label.text = "No locked encounter selected."
		return

	var label := Label.new()
	label.text = "%s\n%s" % [encounter_title, product_id]
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	package_list.add_child(label)

	purchase_button = Button.new()
	purchase_button.text = "Buy and download"
	purchase_button.disabled = true
	purchase_button.pressed.connect(_on_purchase_pressed)
	package_list.add_child(purchase_button)

	status_label.text = "Preparing payment."

func _start_payment_service() -> void:
	if encounter_id < 0:
		return
	if OS.get_name() == "Android":
		_start_android_billing()
	elif OS.get_name() == "iOS":
		_start_ios_iap()
	else:
		_show_payment_unavailable("Payments are available on Android and iOS builds.")

func _start_android_billing() -> void:
	if not Engine.has_singleton("GodotGooglePlayBilling"):
		_show_payment_unavailable(
			"Google Play Billing is not installed. Add and enable the Godot Google Play Billing plugin.")
		return

	android_billing = ANDROID_BILLING_CLIENT.new()
	_connect_plugin_signal(android_billing, "connected", _on_android_connected)
	_connect_plugin_signal(android_billing, "connect_error", _on_android_connect_error)
	_connect_plugin_signal(android_billing, "query_product_details_response", _on_android_query_product_details_response)
	_connect_plugin_signal(android_billing, "query_purchases_response", _on_android_query_purchases_response)
	_connect_plugin_signal(android_billing, "on_purchase_updated", _on_android_purchase_updated)
	_connect_plugin_signal(android_billing, "acknowledge_purchase_response", _on_android_acknowledge_purchase_response)

	status_label.text = "Connecting to Google Play."
	android_billing.call("start_connection")

func _start_ios_iap() -> void:
	if not Engine.has_singleton("IOSInAppPurchase"):
		_show_payment_unavailable(
			"Apple in-app purchase support is not installed. Add and enable an iOS IAP plugin.")
		return

	ios_iap = Engine.get_singleton("IOSInAppPurchase")
	_connect_plugin_signal(ios_iap, "response", _on_ios_iap_response)
	ios_iap.request("startUpdateTask", {})
	status_label.text = "Loading App Store product."
	ios_iap.request("products", {"productIDs": [product_id]})
	ios_iap.request("transactionCurrentEntitlements", {})

func _connect_plugin_signal(plugin, signal_name: String, callback: Callable) -> void:
	if plugin != null and plugin.has_signal(signal_name) and not plugin.is_connected(signal_name, callback):
		plugin.connect(signal_name, callback)

func _on_purchase_pressed() -> void:
	if android_billing != null:
		status_label.text = "Opening Google Play."
		var result: Dictionary = android_billing.call("purchase", product_id)
		if int(result.get("response_code", -1)) != BILLING_RESPONSE_OK:
			status_label.text = "Google Play purchase failed to open."
	elif ios_iap != null:
		status_label.text = "Opening App Store."
		ios_iap.request("purchase", {"productID": product_id})

func _on_android_connected() -> void:
	status_label.text = "Loading Google Play product."
	android_billing.call("query_product_details", [product_id], PRODUCT_TYPE_INAPP)
	android_billing.call("query_purchases", PRODUCT_TYPE_INAPP)

func _on_android_connect_error(response_code: int, debug_message: String) -> void:
	_show_payment_unavailable("Google Play Billing failed: %s (%d)" % [debug_message, response_code])

func _on_android_query_product_details_response(query_result: Dictionary) -> void:
	if int(query_result.get("response_code", -1)) != BILLING_RESPONSE_OK:
		_show_payment_unavailable("Google Play product query failed.")
		return

	var product_details: Array = query_result.get("product_details", [])
	if product_details.is_empty():
		_show_payment_unavailable("Product not found in Google Play: %s" % product_id)
		return
	if purchase_button:
		purchase_button.disabled = false
		purchase_button.text = "Buy and download"
	status_label.text = "Ready for payment."

func _on_android_query_purchases_response(query_result: Dictionary) -> void:
	if int(query_result.get("response_code", -1)) != BILLING_RESPONSE_OK:
		return
	_process_android_purchases(query_result.get("purchases", []))

func _on_android_purchase_updated(result: Dictionary) -> void:
	if int(result.get("response_code", -1)) != BILLING_RESPONSE_OK:
		status_label.text = "Payment was not completed."
		return
	_process_android_purchases(result.get("purchases", []))

func _process_android_purchases(purchases: Array) -> void:
	for purchase in purchases:
		if _android_purchase_matches(purchase):
			if bool(purchase.get("is_acknowledged", false)):
				_complete_purchase("google_play", _purchase_id_from_android_purchase(purchase))
			else:
				pending_android_purchase = purchase
				android_billing.call("acknowledge_purchase", purchase.get("purchase_token", ""))
			return

func _on_android_acknowledge_purchase_response(result: Dictionary) -> void:
	if int(result.get("response_code", -1)) == BILLING_RESPONSE_OK:
		_complete_purchase("google_play", _purchase_id_from_android_purchase(pending_android_purchase))
		pending_android_purchase = {}
	else:
		status_label.text = "Payment acknowledgement failed."

func _android_purchase_matches(purchase: Dictionary) -> bool:
	var product_ids = purchase.get("product_ids", [])
	return product_id in product_ids and int(purchase.get("purchase_state", -1)) == PURCHASE_STATE_PURCHASED

func _on_ios_iap_response(response_name: String, data: Dictionary) -> void:
	match response_name:
		"products":
			if data.get("result", "") == "success" and not data.get("products", []).is_empty():
				if purchase_button:
					purchase_button.disabled = false
				status_label.text = "Ready for payment."
			else:
				_show_payment_unavailable("Product not found in App Store: %s" % product_id)
		"purchase":
			if data.get("result", "") == "success" and str(data.get("productID", "")) == product_id:
				_complete_purchase("app_store", _purchase_id_from_ios_purchase(data))
			else:
				status_label.text = "Payment was not completed."
		"transactionCurrentEntitlements":
			for transaction in data.get("transactions", []):
				if str(transaction.get("productID", "")) == product_id:
					_complete_purchase("app_store", _purchase_id_from_ios_purchase(transaction))
					return

func _complete_purchase(store: String, purchase_id: String) -> void:
	status_label.text = "Payment complete. Downloading encounter."
	if purchase_button:
		purchase_button.disabled = true
	_write_purchase_privilege(store, purchase_id)
	DownloadManagerAutoload.queue_encounter(encounter_id)

func _write_purchase_privilege(store: String, purchase_id: String) -> void:
	_ensure_purchase_dir()
	var purchases := _read_purchase_privileges()
	purchases[product_id] = {
		"catalog_id": EncounterAutoloadSingleton.PAYMENT_CATALOG_ID,
		"encounter_id": encounter_id,
		"purchase_id": purchase_id,
		"product_id": product_id,
		"store": store,
		"timestamp": _utc_timestamp(),
	}

	var file := FileAccess.open(PURCHASES_FILE, FileAccess.WRITE)
	if not file:
		push_error("Failed to write purchase privilege: %s" % PURCHASES_FILE)
		return
	file.store_string(JSON.stringify(purchases, "\t"))
	file.close()

func _read_purchase_privileges() -> Dictionary:
	if not FileAccess.file_exists(PURCHASES_FILE):
		return {}
	var file := FileAccess.open(PURCHASES_FILE, FileAccess.READ)
	if not file:
		return {}
	var text := file.get_as_text()
	file.close()
	if text == "":
		return {}
	var data: Variant = JSON.parse_string(text)
	return data if data is Dictionary else {}

func _ensure_purchase_dir() -> void:
	var dir := DirAccess.open("user://")
	if dir:
		dir.make_dir_recursive("user://data")

func _utc_timestamp() -> String:
	return Time.get_datetime_string_from_system(true) + "Z"

func _purchase_id_from_android_purchase(purchase: Dictionary) -> String:
	var order_id := str(purchase.get("order_id", ""))
	if order_id != "":
		return order_id
	return str(purchase.get("purchase_token", ""))

func _purchase_id_from_ios_purchase(purchase: Dictionary) -> String:
	for key in ["transactionID", "transaction_id", "id", "originalTransactionID", "original_transaction_id"]:
		var value := str(purchase.get(key, ""))
		if value != "":
			return value
	return str(purchase.get("productID", product_id))

func _show_payment_unavailable(message: String) -> void:
	status_label.text = message
	if purchase_button:
		purchase_button.disabled = true

func _on_menu_pressed() -> void:
	get_tree().change_scene_to_file(MAIN_MENU)
