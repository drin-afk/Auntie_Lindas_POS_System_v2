# How to Run Auntie Linda's POS Preview on an Emulator

This guide shows two ways to preview **Auntie Linda's POS System**:
1. **Android Emulator (`emulator-5554`)** — Full Android phone or tablet simulation.
2. **Built-In Live Phone Emulator Preview** — Instant phone/tablet viewport simulation inside Windows Desktop or Chrome Web without waiting for an Android AVD.

---

## 1. Clone the Repository from GitHub

**Prerequisites:** Make sure **Git** and **Flutter SDK (`>= 3.3.0`)** are installed on your machine.

### Option A — Terminal (PowerShell)
```powershell
git clone https://github.com/drin-afk/Auntie_Lindas_POS_System_v2.git
cd Auntie_Lindas_POS_System_v2
```

### Option B — VS Code
1. Press `Ctrl+Shift+P` to open the Command Palette.
2. Run **Git: Clone** and paste:
   ```text
   https://github.com/drin-afk/Auntie_Lindas_POS_System_v2.git
   ```
3. Choose a destination folder and open the cloned repository.

> **Pulling latest updates later:** Run `git pull origin main` inside the project folder.

---

## 2. One-Time Setup

1. Open a PowerShell terminal inside the cloned project folder (`Auntie_Lindas_POS_System_v2`) and install Flutter packages:
   ```powershell
   flutter pub get
   ```
2. *(Optional for Cloud Sync)* Make sure your local `database_connection.json` file exists in the project root (it is ignored by `.gitignore` and should never be committed).
   - If you only want to preview the app locally in offline-first mode, you can skip `database_connection.json` and omit the `--dart-define-from-file=database_connection.json` flag below.

---

## 3. Option 1: Run on an Android Emulator (`emulator-5554`)

### A. Easiest Way (Using VS Code)
1. Start an Android Virtual Device (AVD) from **Android Studio → Device Manager**, or launch one from the terminal:
   ```powershell
   flutter emulators
   flutter emulators --launch POS_Tablet_API_35
   ```
2. In VS Code, open **Run and Debug** (`Ctrl+Shift+D`).
3. Select **"Auntie Linda's POS (Android Tablet Emulator)"** from the dropdown.
4. Press **F5** to build and launch the preview on `emulator-5554`.

### B. Using PowerShell Terminal
1. Check available emulators and start one:
   ```powershell
   flutter emulators
   flutter emulators --launch POS_Tablet_API_35
   ```
2. Confirm the emulator is online:
   ```powershell
   flutter devices
   ```
3. Run the POS app on the emulator:
   ```powershell
   # With Supabase cloud config (local database_connection.json):
   flutter run -d emulator-5554 --dart-define-from-file=database_connection.json

   # Or in offline local mode (no config file needed):
   flutter run -d emulator-5554
   ```

---

## 4. Option 2: Built-In Live Phone Emulator Preview (Fastest)

If you want to preview mobile and tablet layouts immediately without booting an Android AVD, the app includes a built-in **Live Phone Emulator Preview** (`PhoneEmulatorShell`) on screens `>= 760px` wide:

1. Launch the app on **Windows Desktop** or **Chrome Web**:
   - **VS Code:** Press `Ctrl+Shift+D`, choose **"Auntie Linda's POS (Chrome Web)"** (or **"Auntie Linda's POS (Debug - Hot Reload)"**), and press **F5**.
   - **Terminal:**
     ```powershell
     # Windows Desktop:
     flutter run -d windows --dart-define-from-file=database_connection.json

     # Or Chrome Web:
     flutter run -d chrome --dart-define-from-file=database_connection.json
     ```
     *(Omit `--dart-define-from-file=database_connection.json` if running offline without the file.)*
2. Click the floating **Phone Emulator toggle pill** in the **bottom-left corner** of the window to open the **Live Phone Emulator Preview** bar.
3. Switch between device presets and **Portrait / Landscape** orientation:
   - **iPhone 15 Pro** (`393 × 852`)
   - **Samsung Galaxy S24** (`360 × 780`)
   - **Google Pixel 8** (`412 × 915`)
   - **Compact Phone (SE)** (`375 × 667`)
   - **Tablet (iPad Mini)** (`1024 × 768`)

---

## 5. Quick Demo Login Credentials

Once the login screen opens, sign in with **Username & Password** or the **Quick 4-Digit PIN** tab:

| Role | Name | Username | Password | 4-Digit PIN |
| :--- | :--- | :--- | :--- | :---: |
| **Cashier** | Claire | `claire` | `password123` | `1234` |
| **Manager** | Marco | `manager` | `manager123` | `5678` |
| **Admin** | Auntie Linda | `linda` | `linda123` | `0000` |

---

## 6. Quick Troubleshooting

- **Hot Reload / Restart in Terminal:** Press `r` for Hot Reload, `R` for Hot Restart, or `q` to stop the preview.
- **Emulator not detected (`emulator-5554`):** Run `flutter doctor` and `flutter devices` to verify Android SDK / ADB sees your running AVD.
- **Error reading `database_connection.json`:** Either place your local `database_connection.json` in the project root or run `flutter run` without `--dart-define-from-file=database_connection.json` to test in offline local mode.
