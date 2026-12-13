# 🌱 LOV FARMS Tracker

A Flutter application for Android and Web (desktop & mobile browsers) to plan plantings (indoor sow, plant out, expected harvests), manage crop varieties, track garden beds, and sync seamlessly with Google Sheets.

---

## 🌟 Key Features

- **Dynamic Planting Calendar**:
  - Automatically calculates indoor seed starting dates, outdoor transplanting dates, direct sowing windows, and harvest windows based on your configurable Spring Last Frost and Fall First Frost dates.
- **Responsive Mobile & Desktop UI**:
  - Android APK for mobile field use, plus a GitHub Pages web app for desktop browsing with an adaptive navigation rail and centered layout.
- **Garden Bed Management**:
  - Add, rename, and delete garden beds and field rows directly from the **Beds** tab, and plant directly into any bed.
- **Pre-Seeded Crop Catalog**:
  - Complete agronomic defaults (days to maturity, in-row spacing, indoor lead weeks, frost tolerance) with support for adding/editing custom varieties.
- **Schedule Cards & 12-Month Gantt Chart**:
  - Milestone stepper cards (`Indoor Sow` → `In Ground` → `Harvest Window`) and a full-year Gantt timeline view.
- **Google Sheets Cloud Sync**:
  - Built-in serverless Google Apps Script backend ([`google_apps_script.js`](./google_apps_script.js)) for syncing plans, beds, and settings across Android and desktop web.

---

## 🚀 Running & Deploying

### Web App (GitHub Pages)
The Flutter web build is automatically deployed to GitHub Pages via [`.github/workflows/deploy-web.yml`](./.github/workflows/deploy-web.yml):
1. In the GitHub repository, go to **Settings** → **Pages**.
2. Under **Build and deployment** → **Source**, select **GitHub Actions**.
3. The app will be live at `https://plerminiaux001-dev.github.io/farm-tracker/`.

### Android APK
Release APKs are automatically built and published to the `latest-apk` GitHub Release via [`.github/workflows/build-apk.yml`](./.github/workflows/build-apk.yml).

### Run Locally
```bash
cd flutter_app
flutter pub get
flutter run -d chrome
```

---

## ☁️ Connecting Google Sheets

1. Create a Google Sheet in your Google Drive (e.g. `Farm Tracker DB`).
2. In Google Sheets, go to **Extensions** → **Apps Script**.
3. Replace the code in `Code.gs` with [`google_apps_script.js`](./google_apps_script.js).
4. Click **Deploy** → **New deployment** → Select type **Web app**.
5. Set *Execute as:* **Me**, and *Who has access:* **Anyone**.
6. Copy the Web App URL and paste it into **Settings** in LOV FARMS Tracker.

---

## 📁 Repository Structure

```
├── flutter_app/            # Cross-platform Flutter app (Android + Web)
├── .github/workflows/      # CI/CD for Android APK releases & GitHub Pages Web
├── google_apps_script.js   # Google Sheets serverless backend template
└── README.md               # Project overview & setup
```

---

## 📄 License
MIT License
