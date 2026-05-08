extends Control

const ANDROID_BILLING_CLIENT := preload("res://addons/GodotGooglePlayBilling/BillingClient.gd")
const PAYMENT_PACKAGE_ITEM_SCENE := preload("res://scenes/payment_package_item.tscn")
const MAIN_MENU := "res://scenes/encounters_menu.tscn"
const PURCHASES_FILE := "user://data/purchases.json"
const RESTORE_CHECKED_FILE := "user://data/restore_purchases_checked.json"
const RESTORE_SUCCESS_FILE := "user://data/restore_purchases_success.json"
const RESTORE_FAILURE_FILE := "user://data/restore_purchases_failure.json"
const PURCHASE_BUTTON_BASE_TEXT := "Purchase Selected"
const RESTORE_BUTTON_BASE_TEXT := "Restore Purchases"
const ANDROID_DEFAULT_PURCHASE_OPTION_ID := "buy"

@onready var status_label: Label = $MainContainer/MarginContainer/Status
@onready var package_list: VBoxContainer = $MainContainer/Body/PackageList
@onready var purchase_button: Button = $MainContainer/Purchase
@onready var restore_button: Button = $MainContainer/Restore
@onready var menu_button: Button = $MainContainer/Menu

var android_billing = null
var ios_iap = null
var ios_iap_kind := ""
var paid_encounters: Array = []
var item_by_encounter_id: Dictionary = {}
var paid_item_by_product_id: Dictionary = {}
var android_purchase_options_by_product_id: Dictionary = {}
var selected_encounter_ids: Array = []
var purchase_queue: Array = []
var active_purchase: Dictionary = {}
var pending_android_purchase: Dictionary = {}
var store_ready := false
var restore_in_progress := false
var restored_purchase_count := 0
var restore_product_ids: Array = []

func _ready():
	if not purchase_button.pressed.is_connected(_on_purchase_pressed):
		purchase_button.pressed.connect(_on_purchase_pressed)
	if not restore_button.pressed.is_connected(_on_restore_pressed):
		restore_button.pressed.connect(_on_restore_pressed)
	menu_button.pressed.connect(_on_menu_pressed)
	_load_paid_encounters()
	_build_payment_view()
	_log_payment_entered()
	_start_payment_service()

func _process(_delta: float) -> void:
	if ios_iap_kind == "in_app_store" and ios_iap != null:
		_poll_in_app_store_events()

func _load_paid_encounters() -> void:
	paid_encounters.clear()
	var local_purchases := _read_purchase_privileges()
	var catalog_paths := _catalog_paths()
	for path in catalog_paths:
		var catalog := _read_catalog(path)
		if catalog.is_empty():
			continue
		for encounter in catalog.get("encounters", []):
			if int(encounter.get("code", Settings.CODE_DOWNLOAD_FREE)) != Settings.CODE_DOWNLOAD_PAID:
				continue
			var encounter_id := int(encounter.get("id", -1))
			var product_id := _product_id_for_encounter(encounter, encounter_id)
			var item := {
				"catalog_id": int(encounter.get("catalog_id", catalog.get("id", -1))),
				"catalog_title": str(catalog.get("title", "Untitled Catalog")),
				"encounter_id": encounter_id,
				"encounter_title": str(encounter.get("title", "Untitled Encounter")),
				"product_id": product_id,
				"purchase_option_id": "",
				"offer_id": "",
				"purchased": _has_local_purchase(local_purchases, encounter_id, product_id),
			}
			paid_encounters.append(item)

	paid_encounters.sort_custom(
		func(a: Dictionary, b: Dictionary):
			return int(a.get("encounter_id", -1)) < int(b.get("encounter_id", -1)))

	_rebuild_paid_item_lookup()

func _catalog_paths() -> Array:
	var paths: Array = []
	for catalogs_dir in [Settings.RES_CONTENT_CATALOGS, Settings.USER_CONTENT_CATALOGS]:
		var dir := DirAccess.open(catalogs_dir)
		if not dir:
			continue
		for catalog_dir in dir.get_directories():
			var path := "%s/%s/%s" % [catalogs_dir, catalog_dir, Settings.CATALOG_FILE]
			if not paths.has(path):
				paths.append(path)
	return paths

func _read_catalog(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if not file:
		return {}
	var text := file.get_as_text()
	file.close()
	var data: Variant = JSON.parse_string(text)
	return data if data is Dictionary else {}

func _product_id_for_encounter(encounter: Dictionary, encounter_id: int) -> String:
	var product_id := str(encounter.get("product_id", ""))
	if product_id != "":
		return product_id
	return Settings.payment_product_id_for_encounter(encounter_id)

func _rebuild_paid_item_lookup() -> void:
	paid_item_by_product_id.clear()
	for item in paid_encounters:
		paid_item_by_product_id[str(item.get("product_id", ""))] = item

func _build_payment_view() -> void:
	for child in package_list.get_children():
		child.queue_free()

	item_by_encounter_id.clear()
	selected_encounter_ids.clear()

	if paid_encounters.is_empty():
		status_label.text = "No paid encounters available."
		purchase_button.text = PURCHASE_BUTTON_BASE_TEXT
		purchase_button.disabled = true
		restore_button.text = RESTORE_BUTTON_BASE_TEXT
		restore_button.disabled = true
		restore_button.visible = false
		return

	for item in paid_encounters:
		var package_item: PaymentPackageItem = PAYMENT_PACKAGE_ITEM_SCENE.instantiate()
		package_list.add_child(package_item)
		package_item.setup_from_data(item)
		package_item.selection_changed.connect(_on_package_selection_changed)
		item_by_encounter_id[int(item.get("encounter_id", -1))] = package_item

	_preselect_requested_encounter()
	status_label.text = "Choose the paid encounters you want."
	_refresh_purchase_button()

func _preselect_requested_encounter() -> void:
	var encounter_id: int = EncounterAutoloadSingleton.PAYMENT_ENCOUNTER_ID
	if encounter_id < 0:
		return
	var item: PaymentPackageItem = item_by_encounter_id.get(encounter_id, null)
	if item and not item.purchased:
		item.set_selected(true)
		if not selected_encounter_ids.has(encounter_id):
			selected_encounter_ids.append(encounter_id)

func _start_payment_service() -> void:
	if paid_encounters.is_empty():
		return
	if OS.get_name() == "Android":
		_start_android_billing()
	elif OS.get_name() == "iOS":
		_start_ios_iap()
	else:
		_show_payment_unavailable("Payments are available on Android and iOS builds.")

func _start_android_billing() -> void:
	if not Engine.has_singleton("GodotGooglePlayBilling"):
		_show_payment_unavailable("Google Play Billing is not installed. Add and enable the Godot Google Play Billing plugin.")
		return

	android_billing = ANDROID_BILLING_CLIENT.new()
	_connect_plugin_signal(android_billing, "connected", _on_android_connected)
	_connect_plugin_signal(android_billing, "connect_error", _on_android_connect_error)
	_connect_plugin_signal(android_billing, "query_product_details_response", _on_android_query_product_details_response)
	_connect_plugin_signal(android_billing, "query_purchases_response", _on_android_query_purchases_response)
	_connect_plugin_signal(android_billing, "on_purchase_updated", _on_android_purchase_updated)
	_connect_plugin_signal(android_billing, "acknowledge_purchase_response", _on_android_acknowledge_purchase_response)

	status_label.text = "Connecting to Google Play."
	android_billing.start_connection()

func _start_ios_iap() -> void:
	if Engine.has_singleton("InAppStore"):
		ios_iap = Engine.get_singleton("InAppStore")
		ios_iap_kind = "in_app_store"
		if ios_iap.has_method("set_auto_finish_transaction"):
			ios_iap.set_auto_finish_transaction(true)
		status_label.text = "Loading App Store products."
		var product_result: int = ios_iap.request_product_info({"product_ids": _all_product_ids()})
		if product_result != OK:
			_show_payment_unavailable("App Store product loading failed to start (%d)." % product_result)
			return
		return

	if Engine.has_singleton("IOSInAppPurchase"):
		ios_iap = Engine.get_singleton("IOSInAppPurchase")
		ios_iap_kind = "ios_in_app_purchase"
		_connect_plugin_signal(ios_iap, "response", _on_ios_iap_response)
		var update_result: int = ios_iap.request("startUpdateTask", {})
		if update_result != OK:
			push_warning("App Store transaction listener did not start cleanly (%d); continuing with product lookup." % update_result)
		status_label.text = "Loading App Store products."
		var products_result: int = ios_iap.request("products", {"productIDs": _all_product_id_array()})
		if products_result != OK:
			_show_payment_unavailable("App Store product loading failed to start (%d)." % products_result)
			return
		return

	_show_payment_unavailable("Apple in-app purchase support is not installed. Add and enable the Godot iOS InAppStore plugin.")

func _connect_plugin_signal(plugin, signal_name: String, callback: Callable) -> void:
	if plugin != null and plugin.has_signal(signal_name) and not plugin.is_connected(signal_name, callback):
		plugin.connect(signal_name, callback)

func _all_product_ids() -> PackedStringArray:
	var product_ids := PackedStringArray()
	for item in paid_encounters:
		product_ids.append(str(item.get("product_id", "")))
	return product_ids

func _all_product_id_array() -> Array:
	var product_ids: Array = []
	for item in paid_encounters:
		product_ids.append(str(item.get("product_id", "")))
	return product_ids

func _poll_in_app_store_events() -> void:
	while ios_iap.get_pending_event_count() > 0:
		var event: Variant = ios_iap.pop_pending_event()
		if event is Dictionary:
			_on_in_app_store_event(event)

func _on_in_app_store_event(event: Dictionary) -> void:
	match str(event.get("type", "")):
		"product_info":
			if event.get("result", "") == "ok" and not event.get("ids", []).is_empty():
				store_ready = true
				status_label.text = "Choose the paid encounters you want."
				_set_items_selectable(true)
				_refresh_purchase_button()
			else:
				var invalid_ids: Variant = event.get("invalid_ids", [])
				var message := "No App Store products were found."
				if not invalid_ids.is_empty():
					var invalid_text := PackedStringArray()
					for invalid_id in invalid_ids:
						invalid_text.append(str(invalid_id))
					message = "%s Invalid IDs: %s" % [message, ", ".join(invalid_text)]
				_show_payment_unavailable(message)
		"purchase":
			var purchase_result := str(event.get("result", ""))
			if purchase_result == "ok":
				var product_id := _ios_event_product_id(event)
				if paid_item_by_product_id.has(product_id):
					_apply_owned_purchase(
						int(paid_item_by_product_id[product_id].get("encounter_id", -1)),
						"app_store",
						_purchase_id_from_ios_purchase(event),
						"success",
						"direct")
			elif purchase_result == "error":
				_handle_ios_purchase_failure(event, "purchase_response")
		"restore":
			var restore_result := str(event.get("result", ""))
			if restore_result == "ok":
				var product_id := _ios_event_product_id(event)
				if paid_item_by_product_id.has(product_id):
					_apply_owned_purchase(
						int(paid_item_by_product_id[product_id].get("encounter_id", -1)),
						"app_store",
						_purchase_id_from_ios_purchase(event),
						"restored",
						"store_restore")
			elif restore_result == "error":
				_finish_restore("App Store restore failed: %s" % str(event.get("error", "")))

func _ios_event_product_id(event: Dictionary) -> String:
	var product_id := str(event.get("product_id", ""))
	if product_id != "":
		return product_id
	return str(event.get("productID", event.get("product id", "")))

func _ios_iap_product_failure_message(data: Dictionary) -> String:
	var message := "No App Store products were found."
	var error := str(data.get("error", data.get("message", data.get("debug_message", ""))))
	if error != "":
		message = "%s %s" % [message, error]
	var invalid_ids: Variant = data.get("invalidProductIDs", data.get("invalid_product_ids", data.get("invalid_ids", [])))
	if invalid_ids is Array and not invalid_ids.is_empty():
		var invalid_text := PackedStringArray()
		for invalid_id in invalid_ids:
			invalid_text.append(str(invalid_id))
		message = "%s Invalid IDs: %s" % [message, ", ".join(invalid_text)]
	return message

func _handle_ios_purchase_failure(data: Dictionary, failure_stage: String) -> void:
	status_label.text = "Payment was not completed."
	_log_purchase_failure(
		active_purchase,
		"app_store",
		str(active_purchase.get("product_id", _ios_event_product_id(data))),
		"direct",
		failure_stage,
		-1,
		str(data.get("result", "Payment was not completed.")))
	purchase_queue.clear()
	active_purchase = {}
	_set_items_selectable(true)
	_refresh_purchase_button()

func _on_package_selection_changed(encounter_id: int, selected: bool) -> void:
	var paid_item := _paid_item_by_encounter_id(encounter_id)
	if not paid_item.is_empty():
		Event.log_payment_event(
			Event.EVENT_PAYMENT_PACKAGE_TOGGLED_TRUE if selected else Event.EVENT_PAYMENT_PACKAGE_TOGGLED_FALSE,
			int(paid_item.get("catalog_id", -1)),
			encounter_id,
			{
				"product_id": str(paid_item.get("product_id", "")),
				"purchase_source": "direct",
				"purchase_timestamp": _utc_timestamp(),
			}
		)
	if selected:
		if not selected_encounter_ids.has(encounter_id):
			selected_encounter_ids.append(encounter_id)
	else:
		selected_encounter_ids.erase(encounter_id)
	_refresh_purchase_button()

func _refresh_purchase_button() -> void:
	if purchase_button == null:
		return
	var selected_count := _selected_unpurchased_items().size()
	purchase_button.text = PURCHASE_BUTTON_BASE_TEXT
	if selected_count > 0:
		purchase_button.text = "%s (%d)" % [purchase_button.text, selected_count]
	purchase_button.disabled = \
		not store_ready or selected_count == 0 or not purchase_queue.is_empty() \
		or not active_purchase.is_empty()
	_refresh_restore_button()

func _refresh_restore_button() -> void:
	if restore_button == null:
		return
	restore_button.text = RESTORE_BUTTON_BASE_TEXT
	restore_button.visible = _should_show_restore_button()
	restore_button.disabled = not store_ready or restore_in_progress \
		or not purchase_queue.is_empty() or not active_purchase.is_empty()

func _selected_unpurchased_items() -> Array:
	var selected_items: Array = []
	for item in paid_encounters:
		var encounter_id := int(item.get("encounter_id", -1))
		if selected_encounter_ids.has(encounter_id) and not bool(item.get("purchased", false)):
			selected_items.append(item)
	return selected_items

func _on_purchase_pressed() -> void:
	purchase_queue = _selected_unpurchased_items()
	if purchase_queue.is_empty():
		status_label.text = "Select at least one unpaid encounter."
		_refresh_purchase_button()
		return
	Event.log_payment_event(
		Event.EVENT_PAYMENT_PURCHASE_BUTTON_PRESSED,
		-1,
		-1,
		{
			"purchase_source": "direct",
			"purchase_timestamp": _utc_timestamp(),
			"selected_eids": purchase_queue.map(func(item): return item.get("encounter_id", -1)),
			"selected_pids": purchase_queue.map(func(item): return item.get("catalog_id", -1)),
			"selected_product_ids": purchase_queue.map(func(item): return item.get("product_id", "")),
		}
	)
	status_label.text = "Starting purchase."
	_start_next_purchase()

func _on_restore_pressed() -> void:
	if not store_ready:
		status_label.text = "Store purchases are still loading."
		_refresh_restore_button()
		return
	if android_billing == null and ios_iap == null:
		status_label.text = "Restore is available on Android and iOS builds."
		_refresh_restore_button()
		return

	restore_in_progress = true
	restored_purchase_count = 0
	restore_product_ids = _unrestored_unpurchased_product_ids()
	status_label.text = "Restoring purchases."
	_set_items_selectable(false)
	_refresh_purchase_button()
	Event.log_payment_event(
		Event.EVENT_PAYMENT_RESTORE_BUTTON_PRESSED,
		-1,
		-1,
		{
			"purchase_source": "store_restore",
			"purchase_timestamp": _utc_timestamp(),
		}
	)

	if android_billing != null:
		android_billing.query_purchases(BillingClient.ProductType.INAPP)
	elif ios_iap_kind == "in_app_store":
		var restore_result: int = ios_iap.restore_purchases()
		if restore_result != OK:
			_finish_restore("App Store restore failed to start (%d)." % restore_result)
			return
		_start_restore_timeout()
	elif ios_iap_kind == "ios_in_app_purchase":
		var entitlement_result: int = ios_iap.request("transactionCurrentEntitlements", {})
		if entitlement_result != OK:
			_finish_restore("App Store restore failed to start (%d)." % entitlement_result)

func _start_next_purchase() -> void:
	if purchase_queue.is_empty():
		active_purchase = {}
		status_label.text = "Selected encounters are ready and downloading."
		_refresh_purchase_button()
		return

	active_purchase = purchase_queue.pop_front()
	var product_id := str(active_purchase.get("product_id", ""))
	var purchase_option_id := _optional_billing_string(active_purchase.get("purchase_option_id", ""))
	var offer_id := _optional_billing_string(active_purchase.get("offer_id", ""))
	if android_purchase_options_by_product_id.has(product_id):
		var purchase_option: Dictionary = android_purchase_options_by_product_id[product_id]
		purchase_option_id = _optional_billing_string(
			purchase_option.get("purchase_option_id", purchase_option_id),
			purchase_option_id)
		offer_id = _optional_billing_string(purchase_option.get("offer_id", offer_id), offer_id)
	if OS.get_name() == "Android" and purchase_option_id == "":
		purchase_option_id = ANDROID_DEFAULT_PURCHASE_OPTION_ID

	for item in item_by_encounter_id.values():
		item.set_selectable(false)

	if android_billing != null:
		status_label.text = "Opening Google Play for %s." % str(active_purchase.get("encounter_title", ""))
		var result: Dictionary = android_billing.purchase(product_id, purchase_option_id, offer_id)
		if int(result.get("response_code", -1)) != BillingClient.BillingResponseCode.OK:
			var failure_code := int(result.get("response_code", -1))
			var failure_message := str(result.get("debug_message", "Google Play purchase failed to open."))
			status_label.text = "Google Play purchase failed to open (%d): %s" % [failure_code, failure_message]
			_log_purchase_failure(
				active_purchase,
				"google_play",
				product_id,
				"direct",
				"launch",
				failure_code,
				failure_message)
			active_purchase = {}
			purchase_queue.clear()
			_set_items_selectable(true)
			_refresh_purchase_button()
	elif ios_iap != null:
		status_label.text = "Opening App Store for %s." % str(active_purchase.get("encounter_title", ""))
		if ios_iap_kind == "in_app_store":
			var result: int = ios_iap.purchase({"product_id": product_id})
			if result != OK:
				_handle_ios_purchase_failure({"result": "App Store purchase failed to open (%d)." % result}, "launch")
		else:
			ios_iap.request("purchase", {"productID": product_id})

func _set_items_selectable(enabled: bool) -> void:
	for item in item_by_encounter_id.values():
		item.set_selectable(enabled)

func _on_android_connected() -> void:
	status_label.text = "Loading Google Play products."
	android_billing.query_product_details(_all_product_ids(), BillingClient.ProductType.INAPP)

func _on_android_connect_error(response_code: int, debug_message: String) -> void:
	_show_payment_unavailable("Google Play Billing failed: %s (%d)" % [debug_message, response_code])

func _on_android_query_product_details_response(query_result: Dictionary) -> void:
	if int(query_result.get("response_code", -1)) != BillingClient.BillingResponseCode.OK:
		_show_payment_unavailable("Google Play product query failed.")
		return

	var product_details: Array = query_result.get("product_details", [])
	_apply_android_product_details(product_details)
	store_ready = not product_details.is_empty()
	if not store_ready:
		_show_payment_unavailable("No Google Play products were found.")
		return
	status_label.text = "Choose the paid encounters you want."
	_set_items_selectable(true)
	_refresh_purchase_button()

func _apply_android_product_details(product_details: Array) -> void:
	android_purchase_options_by_product_id.clear()
	for details in product_details:
		if not details is Dictionary:
			continue
		var product_id := str(details.get("product_id", ""))
		if product_id == "":
			continue
		var offer := _first_one_time_purchase_offer(details)
		var purchase_option := {
			"purchase_option_id": _optional_billing_string(offer.get("purchase_option_id", "")),
			"offer_id": _optional_billing_string(offer.get("offer_id", "")),
			"formatted_price": _optional_billing_string(offer.get("formatted_price", "")),
		}
		android_purchase_options_by_product_id[product_id] = purchase_option
		if paid_item_by_product_id.has(product_id):
			paid_item_by_product_id[product_id]["purchase_option_id"] = purchase_option["purchase_option_id"]
			paid_item_by_product_id[product_id]["offer_id"] = purchase_option["offer_id"]
			paid_item_by_product_id[product_id]["formatted_price"] = purchase_option["formatted_price"]

func _first_one_time_purchase_offer(product_details: Dictionary) -> Dictionary:
	var offers: Variant = product_details.get("one_time_purchase_offer_details_list", [])
	if offers is Array:
		for offer in offers:
			if offer is Dictionary \
			and _optional_billing_string(offer.get("purchase_option_id", "")) == ANDROID_DEFAULT_PURCHASE_OPTION_ID:
				return offer
		for offer in offers:
			if offer is Dictionary:
				return offer
	return {}

func _optional_billing_string(value: Variant, fallback := "") -> String:
	if value == null:
		return fallback
	var text := str(value)
	if text == "<null>" or text == "null":
		return fallback
	return text

func _on_android_query_purchases_response(query_result: Dictionary) -> void:
	if int(query_result.get("response_code", -1)) != BillingClient.BillingResponseCode.OK:
		if restore_in_progress:
			_finish_restore("Google Play restore failed.")
		return
	_process_android_restore_purchases(query_result.get("purchases", []))
	if restore_in_progress:
		_finish_restore()

func _on_android_purchase_updated(result: Dictionary) -> void:
	if int(result.get("response_code", -1)) != BillingClient.BillingResponseCode.OK:
		status_label.text = "Payment was not completed."
		_log_purchase_failure(
			active_purchase,
			"google_play",
			str(active_purchase.get("product_id", "")),
			"direct",
			"purchase_response",
			int(result.get("response_code", -1)),
			str(result.get("debug_message", "Payment was not completed.")))
		purchase_queue.clear()
		active_purchase = {}
		_set_items_selectable(true)
		_refresh_purchase_button()
		return
	_process_android_new_purchase(result.get("purchases", []))

func _process_android_restore_purchases(purchases: Array) -> void:
	for purchase in purchases:
		var encounter := _encounter_from_android_purchase(purchase)
		if encounter.is_empty():
			continue
		var encounter_id := int(encounter.get("encounter_id", -1))
		_apply_owned_purchase(
			encounter_id,
			"google_play",
			_purchase_id_from_android_purchase(purchase),
			"restored",
			"store_restore")

func _process_android_new_purchase(purchases: Array) -> void:
	for purchase in purchases:
		var encounter := _encounter_from_android_purchase(purchase)
		if encounter.is_empty():
			continue
		var encounter_id := int(encounter.get("encounter_id", -1))
		if bool(purchase.get("is_acknowledged", false)):
			_apply_owned_purchase(
				encounter_id,
				"google_play",
				_purchase_id_from_android_purchase(purchase),
				"success",
				"direct")
			return
		pending_android_purchase = purchase
		android_billing.acknowledge_purchase(str(purchase.get("purchase_token", "")))
		return

func _encounter_from_android_purchase(purchase: Dictionary) -> Dictionary:
	var product_ids = purchase.get("product_ids", [])
	for product in product_ids:
		var product_id := str(product)
		if int(purchase.get("purchase_state", -1)) == BillingClient.PurchaseState.PURCHASED \
		and paid_item_by_product_id.has(product_id):
			return paid_item_by_product_id[product_id]
	return {}

func _on_android_acknowledge_purchase_response(result: Dictionary) -> void:
	if int(result.get("response_code", -1)) == BillingClient.BillingResponseCode.OK:
		var encounter := _encounter_from_android_purchase(pending_android_purchase)
		if not encounter.is_empty():
			_apply_owned_purchase(
				int(encounter.get("encounter_id", -1)),
				"google_play",
				_purchase_id_from_android_purchase(pending_android_purchase),
				"success",
				"direct")
		pending_android_purchase = {}
	else:
		status_label.text = "Payment acknowledgement failed."
		var encounter := _encounter_from_android_purchase(pending_android_purchase)
		var failed_item := encounter if not encounter.is_empty() else active_purchase
		_log_purchase_failure(
			failed_item,
			"google_play",
			str(failed_item.get("product_id", "")),
			"direct",
			"acknowledge",
			int(result.get("response_code", -1)),
			str(result.get("debug_message", "Payment acknowledgement failed.")))
		purchase_queue.clear()
		active_purchase = {}
		_set_items_selectable(true)
		_refresh_purchase_button()

func _on_ios_iap_response(response_name: String, data: Dictionary) -> void:
	match response_name:
		"products":
			if data.get("result", "") == "success" and not data.get("products", []).is_empty():
				store_ready = true
				status_label.text = "Choose the paid encounters you want."
				_set_items_selectable(true)
				_refresh_purchase_button()
			else:
				_show_payment_unavailable(_ios_iap_product_failure_message(data))
		"purchase":
			if data.get("result", "") == "success":
				var product_id := _ios_event_product_id(data)
				if paid_item_by_product_id.has(product_id):
					_apply_owned_purchase(
						int(paid_item_by_product_id[product_id].get("encounter_id", -1)),
						"app_store",
						_purchase_id_from_ios_purchase(data),
						"success",
						"direct")
			else:
				_handle_ios_purchase_failure(data, "purchase_response")
		"transactionCurrentEntitlements":
			for transaction in data.get("transactions", []):
				var product_id := _ios_event_product_id(transaction)
				if paid_item_by_product_id.has(product_id):
					_apply_owned_purchase(
						int(paid_item_by_product_id[product_id].get("encounter_id", -1)),
						"app_store",
						_purchase_id_from_ios_purchase(transaction),
						"restored",
						"store_restore")
			if restore_in_progress:
				_finish_restore()

func _apply_owned_purchase(
	encounter_id: int,
	store: String,
	purchase_id: String,
	purchase_state: String,
	purchase_source: String
) -> void:
	var paid_item := _paid_item_by_encounter_id(encounter_id)
	var product_id := str(paid_item.get("product_id", Settings.payment_product_id_for_encounter(encounter_id)))
	if not paid_item.is_empty():
		paid_item["purchased"] = true
		paid_item_by_product_id[product_id] = paid_item

	var item: PaymentPackageItem = item_by_encounter_id.get(encounter_id, null)
	if item:
		item.set_purchased(true)

	selected_encounter_ids.erase(encounter_id)
	_write_purchase_privilege(store, purchase_id, paid_item)
	Event.log_payment_event(
		Event.EVENT_PAYMENT_PURCHASE_RESPONSE_SUCCESS,
		int(paid_item.get("catalog_id", -1)),
		encounter_id,
		{
			"store": store,
			"product_id": product_id,
			"purchase_id": purchase_id,
			"purchase_state": purchase_state,
			"purchase_source": purchase_source,
			"purchase_timestamp": _utc_timestamp(),
		}
	)
	if purchase_source == "store_restore" and restore_in_progress:
		restored_purchase_count += 1

	if not active_purchase.is_empty() and int(active_purchase.get("encounter_id", -1)) == encounter_id:
		active_purchase = {}
		if purchase_queue.is_empty():
			_set_items_selectable(true)
			_refresh_purchase_button()
		else:
			status_label.text = "Continuing with the next selected encounter."
			_refresh_purchase_button()
			_start_next_purchase.call_deferred()

func _paid_item_by_encounter_id(encounter_id: int) -> Dictionary:
	for item in paid_encounters:
		if int(item.get("encounter_id", -1)) == encounter_id:
			return item
	return {}

func _is_encounter_installed(encounter_id: int) -> bool:
	var res_path := "%s/%d/%s" % [Settings.RES_CONTENT_ENCOUNTERS, encounter_id, Settings.ENCOUNTER_FILE]
	var user_path := "%s/%d/%s" % [Settings.USER_CONTENT_ENCOUNTERS, encounter_id, Settings.ENCOUNTER_FILE]
	return FileAccess.file_exists(res_path) or FileAccess.file_exists(user_path)

func _write_purchase_privilege(store: String, purchase_id: String, paid_item: Dictionary) -> void:
	_ensure_purchase_dir()
	var purchases := _read_purchase_privileges()
	var product_id := str(paid_item.get("product_id", ""))
	purchases[_purchase_entitlement_key(int(paid_item.get("encounter_id", -1)))] = {
		"catalog_id": int(paid_item.get("catalog_id", -1)),
		"encounter_id": int(paid_item.get("encounter_id", -1)),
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

func _has_local_purchase(purchases: Dictionary, encounter_id: int, product_id: String) -> bool:
	if purchases.has(_purchase_entitlement_key(encounter_id)):
		return true
	return purchases.has(product_id)

func _has_unpurchased_paid_encounter() -> bool:
	for item in paid_encounters:
		if not bool(item.get("purchased", false)):
			return true
	return false

func _should_show_restore_button() -> bool:
	return store_ready and not _unrestored_unpurchased_product_ids().is_empty()

func _unrestored_unpurchased_product_ids() -> Array:
	var checked_product_ids := _read_restore_checked_product_ids()
	var unrestored_product_ids: Array = []
	for item in paid_encounters:
		if bool(item.get("purchased", false)):
			continue
		var product_id := str(item.get("product_id", ""))
		if product_id == "" or checked_product_ids.has(product_id) or unrestored_product_ids.has(product_id):
			continue
		unrestored_product_ids.append(product_id)
	return unrestored_product_ids

func _purchase_entitlement_key(encounter_id: int) -> String:
	return "encounter_%d" % encounter_id

func _ensure_purchase_dir() -> void:
	var dir := DirAccess.open("user://")
	if dir:
		dir.make_dir_recursive("user://data")

func _read_restore_checked_product_ids() -> Array:
	var product_ids := _read_restore_product_ids(RESTORE_CHECKED_FILE)
	for product_id in _read_restore_product_ids(RESTORE_SUCCESS_FILE):
		if not product_ids.has(product_id):
			product_ids.append(product_id)
	return product_ids

func _read_restore_product_ids(path: String) -> Array:
	if not FileAccess.file_exists(path):
		return []
	var file := FileAccess.open(path, FileAccess.READ)
	if not file:
		return []
	var text := file.get_as_text()
	file.close()
	if text == "":
		return []
	var data: Variant = JSON.parse_string(text)
	if not data is Dictionary:
		return []
	var product_ids: Variant = data.get("product_ids", [])
	return product_ids if product_ids is Array else []

func _mark_restore_checked() -> void:
	_ensure_purchase_dir()
	var product_ids := _read_restore_checked_product_ids()
	for product_id in restore_product_ids:
		if not product_ids.has(product_id):
			product_ids.append(product_id)
	var file := FileAccess.open(RESTORE_CHECKED_FILE, FileAccess.WRITE)
	if not file:
		push_error("Failed to write restore checked marker: %s" % RESTORE_CHECKED_FILE)
		return
	file.store_string(JSON.stringify({
		"product_ids": product_ids,
		"restored_purchase_count": restored_purchase_count,
		"timestamp": _utc_timestamp(),
	}, "\t"))
	file.close()

func _mark_restore_successful() -> void:
	_ensure_purchase_dir()
	var product_ids := _read_restore_checked_product_ids()
	var file := FileAccess.open(RESTORE_SUCCESS_FILE, FileAccess.WRITE)
	if not file:
		push_error("Failed to write restore success marker: %s" % RESTORE_SUCCESS_FILE)
		return
	file.store_string(JSON.stringify({
		"product_ids": product_ids,
		"restored_purchase_count": restored_purchase_count,
		"timestamp": _utc_timestamp(),
	}, "\t"))
	file.close()

func _mark_restore_failed(message: String) -> void:
	_ensure_purchase_dir()
	var file := FileAccess.open(RESTORE_FAILURE_FILE, FileAccess.WRITE)
	if not file:
		push_error("Failed to write restore failure marker: %s" % RESTORE_FAILURE_FILE)
		return
	file.store_string(JSON.stringify({
		"message": message,
		"product_ids": restore_product_ids,
		"timestamp": _utc_timestamp(),
	}, "\t"))
	file.close()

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
	return _ios_event_product_id(purchase)

func _show_payment_unavailable(message: String) -> void:
	store_ready = false
	restore_in_progress = false
	status_label.text = message
	_set_items_selectable(false)
	_refresh_purchase_button()

func _start_restore_timeout() -> void:
	var timer := get_tree().create_timer(5.0)
	timer.timeout.connect(_finish_restore_if_pending)

func _finish_restore_if_pending() -> void:
	if restore_in_progress:
		_finish_restore()

func _finish_restore(message := "") -> void:
	var restore_succeeded := restored_purchase_count > 0
	var restore_checked := message == ""
	if message == "":
		if restore_succeeded:
			message = "Purchases restored."
		else:
			message = "No previous purchases were found."
	if restore_checked:
		_mark_restore_checked()
	if restore_succeeded:
		_mark_restore_successful()
	else:
		_mark_restore_failed(message)
	restore_in_progress = false
	status_label.text = message
	_set_items_selectable(true)
	_refresh_purchase_button()

func _log_payment_entered() -> void:
	var encounter_id: int = EncounterAutoloadSingleton.PAYMENT_ENCOUNTER_ID
	var paid_item := _paid_item_by_encounter_id(encounter_id)
	Event.log_payment_event(
		Event.EVENT_PAYMENT_ENTERED,
		int(paid_item.get("catalog_id", -1)) if not paid_item.is_empty() else -1,
		encounter_id,
		{}
	)

func _log_purchase_failure(
	paid_item: Dictionary,
	store: String,
	product_id: String,
	purchase_source: String,
	failure_stage: String,
	failure_code: int,
	failure_message: String
) -> void:
	var purchase_prop := {
		"store": store,
		"product_id": product_id,
		"purchase_id": "",
		"purchase_state": "failure",
		"purchase_source": purchase_source,
		"purchase_timestamp": _utc_timestamp(),
		"failure_stage": failure_stage,
	}
	if failure_code >= 0:
		purchase_prop["failure_code"] = failure_code
	if failure_message != "":
		purchase_prop["failure_message"] = failure_message
	Event.log_payment_event(
		Event.EVENT_PAYMENT_PURCHASE_RESPONSE_FAILURE,
		int(paid_item.get("catalog_id", -1)) if not paid_item.is_empty() else -1,
		int(paid_item.get("encounter_id", -1)) if not paid_item.is_empty() else -1,
		purchase_prop
	)

func _on_menu_pressed() -> void:
	EncounterAutoloadSingleton.PAYMENT_ENCOUNTER_ID = -1
	get_tree().change_scene_to_file(MAIN_MENU)
