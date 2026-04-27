extends Node

# Content directory
const CATALOG_FILE            := "catalog.json"
const ENCOUNTER_FILE          := "encounter.json"
const RES_CONTENT             := "res://content"
const RES_CONTENT_CATALOGS    := RES_CONTENT + "/catalogs"
const RES_CONTENT_ENCOUNTERS  := RES_CONTENT + "/encounters"
const USER_CONTENT            := "user://content"
const USER_CONTENT_CATALOGS   := USER_CONTENT + "/catalogs"
const USER_CONTENT_ENCOUNTERS := USER_CONTENT + "/encounters"

# Remote sources
const PACKAGE_REMOTE_SRC  := "https://paralevels.com/resources/data/le/le_data/packages/list.json"
const ENCOUNTER_REMOTE_SRC := "https://paralevels.com/resources/data/le/le_data/encounters/list.json"

# Remote package list JSON item
#    {
#        "id": 2000,
#        "title": "Being In The Mist",
#        "description": "Each step forward unveils a new scene.",
#        "package_file": "2000.zip",
#        "package_size": "13 MB",
#        "package_url": "https://objectstorage.us-ashburn-1.oraclecloud.com/n/id2terd6kpnp/b/paralevelss-bucket-0/o/2000.zip",
#        "archive_url": "https://paralevels.com/resources/data/le/le_data/packages/2000.zip",
#        "image_url": "https://objectstorage.us-ashburn-1.oraclecloud.com/n/id2terd6kpnp/b/paralevelss-bucket-0/o/2000.webp",
#        "version": "1.0.0"
#    }
#
# Remote encounter list JSON item
#    {
#        "id": 1000000,
#        "package_file": "1000000.zip",
#        "package_size": "3.6 MB",
#        "package_url": "https://objectstorage.us-ashburn-1.oraclecloud.com/n/id2terd6kpnp/b/paralevelss-bucket-0/o/1000000.zip",
#        "archive_url": "https://paralevels.com/resources/data/le/le_data/encounters/1000000.zip"
#    }

# Save directory
const USER_DATA_SAVE := "user://data/save"

# Cache directory
const USER_CACHE                     := "user://cache"
const USER_CACHE_PACKAGES            := USER_CACHE + "/packages"
const USER_CACHE_PACKAGES_IMAGES     := USER_CACHE_PACKAGES + "/images"
const USER_CACHE_DOWNLOADS           := USER_CACHE + "/downloads"
const USER_CACHE_DOWNLOADS_PACKAGES  := USER_CACHE_DOWNLOADS + "/packages"

# Access Codes
const CODE_NULL = 0
const CODE_INCLUDED_FREE = 100
const CODE_DOWNLOAD_FREE = 101
const CODE_DOWNLOAD_PAID = 102

const PRICE_DOWNLOAD_PAID = "0.99 USD" # Encounter package price
# Use PRICE_ prefix for future prices

# Store product IDs must match the products configured in Google Play Console
# and App Store Connect.
const PAYMENT_PRODUCT_PREFIX := "com.paralevels.liminalencounters.encounter."

func payment_product_id_for_encounter(encounter_id: int) -> String:
	return "%s%d" % [PAYMENT_PRODUCT_PREFIX, encounter_id]

# Colors
const ACTION_GREEN = Color(0.0, 0.47, 0.25, 1.0)
const PROGRESS_ORANGE = Color(1.0, 0.555, 0.27, 1.0)
const COMPLETE_PURPLE = Color(0.17, 0.0, 0.64, 1.0)
const LOCKED_GRAY = Color(0.282, 0.282, 0.282, 1.0)
const ALARM_RED = Color(0.450, 0.075, 0.075)
