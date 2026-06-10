# 📦 Inventory Manager — iOS / SwiftUI

A native **iOS app** for small businesses and shops to manage stock, sales,
expenses and loans from their phone — with an AI restock assistant, QR
scanning, CSV import/export, a multi-language interface and a home-screen
widget.

Built entirely in **Swift + SwiftUI**.

---

## ✨ Features

- **Inventory tracking** — add, edit and organise items with quantities,
  prices, categories and low-stock thresholds.
- **QR / barcode scanning** — scan products to add or look them up instantly.
- **Fast Sell** — a quick checkout flow to record sales in seconds.
- **Stock take** — guided counting to reconcile real stock against the system.
- **Expenses & loans** — log business expenses and track money lent/borrowed.
- **AI restock assistant** — an in-app AI chat that suggests what to restock
  based on your data. The API key is stored **securely in the iOS Keychain**
  (never in code or backups).
- **CSV import / export** — move data in and out for backups and reporting.
- **Dashboard & analytics** — at-a-glance overview of stock value and activity.
- **Multi-language UI** — localized interface (see `Localization.swift`).
- **App Lock** — biometric / passcode protection for sensitive data.
- **Home-screen Widget** — `InventoryWidget` surfaces key stats via WidgetKit.
- **Guided tour** — a built-in onboarding walkthrough for new users.

---

## 🛠️ Tech Stack

| Area | Technology |
|------|------------|
| Language | Swift |
| UI | SwiftUI |
| Widget | WidgetKit |
| Persistence | SwiftData / local storage |
| Scanning | AVFoundation (camera / QR) |
| Security | Keychain, biometric App Lock |
| AI | OpenAI-compatible chat (user-supplied key) |

---

## 🚀 Getting Started

### Requirements
- macOS with **Xcode 15+**
- iOS 17+ device or simulator

### Run it
```bash
git clone https://github.com/zouhairy03/Inventory_Ios_app.git
cd Inventory_Ios_app
open "inventory app.xcodeproj"
```
Then select a simulator (or your device) and press **▶ Run** (⌘R).

### Enable the AI assistant (optional)
Open **Settings → AI** inside the app and paste your own AI API key. It is
stored in the device Keychain and stays on your device.

---

## 📂 Project Structure

```
inventory app.xcodeproj      → Xcode project
inventory app/               → app source (SwiftUI views, models, services)
  ├─ DashboardView.swift
  ├─ AddEditItemView.swift / ItemDetailView.swift
  ├─ QRScannerView.swift
  ├─ FastSellView.swift / StockTakeView.swift
  ├─ ExpensesView.swift / Loan.swift
  ├─ AIChatService.swift / AIKeyStore.swift   → AI assistant
  ├─ AppLock.swift                            → biometric lock
  ├─ Localization*.swift                      → multi-language
  └─ CSVManager.swift                         → import / export
InventoryWidget/             → home-screen widget (WidgetKit)
```

---

## 👤 Author

**Zouhair Youssef** — Full-Stack & iOS Developer
[github.com/zouhairy03](https://github.com/zouhairy03)
