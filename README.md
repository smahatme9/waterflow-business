# WaterFlow Business (Flutter + Firebase RTDB)

Production-ready water jar and bottle delivery management application built with Flutter 3, Riverpod, GoRouter, and Firebase Realtime Database — with an instant **Local Demo Mode** fallback so every workflow can be explored before connecting Firebase.

## Highlights
- **3 Roles**: Vendor / Owner, Delivery Staff, Customer
- **6 Product SKUs**: 20L Normal Jar, 20L Camper/Insulated Bottle, 2L, 1L, 500ml, Bottle Box
- **Core Workflows**: Onboarding, Auth (OTP + Demo), KPI Dashboard, Customers & Route Groups, Phone Contact Import, Offline India States/Cities Dropdown, Monthly Delivery Card, QR Generate & Scan, Give/Take Jar Ledger, Orders + Full-Screen Alarm, Google Maps Markers, Inventory & Vehicle Load/Unload, Hindi-ready PDF Billing + Direct WhatsApp Share, Accounting & UPI QR, Maintenance Logs, Reports (`fl_chart`) + CSV Export, Staff Management
- **Native Android Bridge**: `MainActivity.kt` + `BillFileProvider.kt` implementing `waterapp/bill_share` and `waterapp/alarm_screen`
- **Firebase RTDB Rules**: Strict vendor-scoped security rules in `firebase/database.rules.json`
- **Tests**: Unit tests (balance math, due math, bill totals, inventory movement, JSON serialization, demo repository) and widget tests

## Quick Start
1. See [`SETUP.md`](SETUP.md) for Firebase, Maps, and UPI setup.
2. Run immediately in **Local Demo Mode**:
   ```bash
   flutter pub get
   flutter run
   ```
3. Run tests and static analysis:
   ```bash
   flutter analyze
   flutter test
   ```
