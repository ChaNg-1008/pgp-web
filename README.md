# pgp-web
PGP Web Bluetooth 控制頁，給自製 Pokémon GO Plus+（Seeed XIAO nRF52840）使用。iOS 用 Bluefy、Android 與電腦用 Chrome 開啟；開發板先在 Serial Monitor 送 WEB ON，Pokémon GO 保持斷線，120 秒內按連線開發板。可查看韌體版本、配對階段、廣播狀態、連線與斷線次數，調整期望實際睡眠 91～720 分鐘（預設 7 小時 10 分，總時段 533 分鐘，台北 22:07～07:00），控制 ADV ON/OFF，清除配對。設定服務沒有密碼，只在可信任環境短暫開啟，用完送 WEB OFF 或按 RES 重開機移除服務。
