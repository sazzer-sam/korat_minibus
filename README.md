# Korat Minibus (สองแถวโคราช)

แอปพลิเคชัน Flutter สำหรับค้นหาข้อมูลรถสองแถวในจังหวัดนครราชสีมา (Android เท่านั้น)
แสดงแผนที่สถานที่ ป้ายรถ และสายรถสองแถว พร้อมระบบสมาชิก รีวิวป้ายรถ และแผงจัดการสำหรับผู้ดูแลระบบ

> โปรเจกต์ปริญญาตรี (Computer Science / IT) — แสดงไว้เป็นผลงาน (source-available, ดู [License](#license))

## ภาพหน้าจอแอป (Screenshots)

| แผนที่และหมุดสถานที่ | รีวิวป้ายรถ | หน้าเข้าสู่ระบบ |
|---|---|---|
| ![Map](docs/screenshots/map.png) | ![Reviews](docs/screenshots/reviews.png) | ![Login](docs/screenshots/login.png) |

## ฟีเจอร์หลัก

- **แผนที่ Interactive** (Google Maps) แสดงสถานที่ / ป้ายรถ / สายรถ พร้อมค้นหาแบบแยกแท็บ
- **เส้นทางสายรถ** วาด polyline บนแผนที่และดูรายละเอียดสายรถที่ผ่านแต่ละป้าย/สถานที่
- **ระบบสมาชิก** สมัคร/เข้าสู่ระบบด้วย Firebase Auth (email/password) แก้ไขชื่อและรูปโปรไฟล์ (Firebase Storage)
- **รีวิวป้ายรถ** ให้คะแนน 1–5 ดาว เขียน/แก้ไข/ลบรีวิวของตัวเอง แสดงคะแนนเฉลี่ย
- **ตำแหน่งปัจจุบัน** ตรวจสอบสิทธิ์ GPS และจำกัดพื้นที่ให้บริการเฉพาะโคราช
- **แผงผู้ดูแลระบบ (Admin)** จัดการสายรถ ป้ายรถ สถานที่ ผู้ใช้ และรีวิว
  - สร้างเส้นทางอัตโนมัติผ่าน Google Routes API (เรียกผ่าน Cloud Function เพื่อซ่อน API key)
  - สร้าง/แก้ไข/ลบผู้ใช้ผ่าน Cloud Functions (ตรวจสิทธิ์ admin ฝั่งเซิร์ฟเวอร์)

## เทคโนโลยีที่ใช้

| ส่วน | เทคโนโลยี |
|---|---|
| Frontend | Flutter 3.32 / Dart 3.8, Provider, RxDart |
| Maps & Location | google_maps_flutter, geolocator, polyline_codec |
| Backend | Firebase Auth, Cloud Firestore, Cloud Storage, Cloud Functions (Node 22, v2 callable) |
| Security | Firestore Security Rules, Storage Rules, admin role ตรวจฝั่งเซิร์ฟเวอร์, Firebase App Check (Play Integrity) |

## โครงสร้างข้อมูล (Firestore)

| Collection | ฟิลด์หลัก | สิทธิ์ |
|---|---|---|
| `Users/{uid}` | `email`, `name`, `role` (`member`/`admin`), `photoUrl`, `createdAt` | อ่าน/แก้ของตัวเอง, admin ดูทั้งหมด |
| `Place/{id}` | `name`, `location` (GeoPoint), `routes` (array ของ route id) | อ่านสาธารณะ, เขียนเฉพาะ admin |
| `Route/{id}` | `name`, `detail`, `color`, `polyline`, `start`, `end`, `waypoints` | อ่านสาธารณะ, เขียนเฉพาะ admin |
| `BusStop/{id}` | `name`, `location`, `routes` | อ่านสาธารณะ, เขียนเฉพาะ admin |
| `Reviews/{id}` | `busStopId`, `userId`, `rating`, `reviewText`, `postAt`, `userName`, `userPhotoUrl` | อ่านสาธารณะ, เขียน/ลบเฉพาะเจ้าของหรือ admin |
| Storage | `profile_images/{uid}/avatar.jpg` | อ่านสาธารณะ, เขียน/ลบเฉพาะเจ้าของ (≤ 5 MB, image/*) |

## โครงสร้างโปรเจกต์

```
lib/
├── main.dart                 # หน้าหลัก (แผนที่ ค้นหา bottom sheet รีวิว)
├── auth_service.dart         # Firebase Auth + Firestore profile
├── auth_state.dart           # ValueNotifier สำหรับ state ผู้ใช้
├── validators.dart           # ฟังก์ชันตรวจสอบข้อมูล (มี unit test)
└── pages/
    ├── login_page.dart, register_page.dart, menu.dart
    ├── edit_profile_page.dart, my_reviews_page.dart, bus_stop_review_page.dart
    ├── pick_location_page.dart        # เลือกตำแหน่ง/วาดเส้นทางบนแผนที่
    └── admin_*.dart                   # หน้าจัดการสำหรับ admin
functions/
├── index.js                  # export Cloud Functions
└── user_functions.js         # createUserAccount / deleteUserAccount / updateUserEmail / getRoutePolyline
firestore.rules / storage.rules / firestore.indexes.json
test/validators_test.dart
.github/workflows/ci.yml
```

## การตั้งค่าและรันโปรเจกต์ (Development Setup)

### 1. สิ่งที่ต้องมี
- Flutter SDK 3.32.x (Dart 3.8+)
- Android SDK + emulator หรืออุปกรณ์ Android (minSdk 23 / Android 6.0+)
- Firebase CLI (`npm i -g firebase-tools`) และ login แล้ว

### 2. ติดตั้ง dependencies
```bash
flutter pub get
(cd functions && npm ci)
```

### 3. ตั้งค่า Firebase ของตัวเอง
1. สร้างโปรเจกต์ Firebase → เพิ่ม Android app ด้วย package name `com.example.korat_minibus`
2. เปิดใช้ **Authentication (Email/Password)**, **Cloud Firestore**, **Storage**, **Cloud Functions** (ต้องใช้ Blaze plan)
3. ดาวน์โหลด `google-services.json` ไปวางที่ `android/app/google-services.json`
   (ไฟล์ตัวอย่างดูที่ `android/app/google-services.json.example` — ไฟล์จริงไม่ถูก commit)
4. แก้ `.firebaserc` ให้ชี้โปรเจกต์ของคุณ (`firebase use <your-project-id>`)

### 4. ตั้งค่า Maps API key (ไม่เก็บใน git)
เพิ่มบรรทัดนี้ใน `android/local.properties` (ไฟล์นี้ไม่ถูก commit):
```properties
MAPS_API_KEY=YOUR_ANDROID_MAPS_API_KEY
```
หรือตั้ง environment variable `MAPS_API_KEY` ตอน build ก็ได้

> **สำคัญ:** จำกัดคีย์ใน Google Cloud Console
> - Maps key: Application restrictions = Android apps (`com.example.korat_minibus` + SHA-1 ของ debug/release keystore), API restrictions = Maps SDK for Android
> - Firebase API key: Application restrictions = Android apps (package + SHA-1 เดียวกัน)

### 5. Deploy rules, indexes และ Cloud Functions
ตั้ง secret สำหรับ Routes API ก่อน (ใช้เฉพาะฟีเจอร์ "สร้างเส้นทาง" ของ admin):
```bash
firebase functions:secrets:set ROUTES_API_KEY
```
> ต้องเปิด **Routes API** ใน Google Cloud Console และสร้างคีย์แยกสำหรับฝั่งเซิร์ฟเวอร์ (คีย์ Android Maps ใช้กับ Routes API ไม่ได้)

จากนั้น deploy (แนะนำแยกคำสั่งเพื่อเลี่ยงปัญหา argument ของ Firebase CLI ในบาง shell):
```bash
firebase deploy --only firestore:rules,firestore:indexes
firebase deploy --only storage
firebase deploy --only functions
```

### 6. ตั้งค่า Firebase App Check
แอปเปิดใช้ App Check ทุกบริการ (Firestore, Storage, Cloud Functions) โดยค่าเริ่มต้นใช้ **Play Integrity** สำหรับ build จริง:
1. เปิดใช้ **Play Integrity API** ใน Google Cloud Console ของโปรเจกต์เดียวกัน
2. Firebase Console → **App Check** → เลือกแอป Android → ลงทะเบียนผู้ให้บริการ **Play Integrity**
3. เปิด **Enforcement** สำหรับ Cloud Firestore, Cloud Storage และ Cloud Functions
   (Cloud Functions ตั้ง `enforceAppCheck: true` ในโค้ดแล้ว จึงมีผลทันทีหลัง deploy)
4. สำหรับ emulator หรือ APK ที่ติดตั้งเอง (sideload) ให้ build ด้วย debug provider แล้วนำ debug token จาก logcat ไปเพิ่มใน Firebase Console → App Check → Manage debug tokens:
   ```bash
   flutter build apk --release --dart-define=APP_CHECK_DEBUG=true
   ```
   token จะขึ้นใน logcat ในรูปแบบ `Enter this debug secret into the allow list ...`

> **หมายเหตุ:** APK production ที่ build ปกติจะใช้ Play Integrity ซึ่งต้องติดตั้งผ่าน Google Play (internal testing/production track) จึงจะผ่านการตรวจสอบ — ถ้าจะแจก APK ให้ติดตั้งตรง ๆ ต้องใช้ debug provider พร้อมลงทะเบียน token ของอุปกรณ์นั้นล่วงหน้า

### 7. สร้างบัญชี admin แรก
1. สมัครสมาชิกผ่านแอป (จะได้ role `member`)
2. ใน Firebase Console → Firestore → `Users/{uid}` → แก้ `role` เป็น `admin`

### 8. รันแอป
```bash
flutter run
```

### 9. Build release (ถ้ามี keystore)
สร้าง `android/key.properties`:
```properties
storePassword=...
keyPassword=...
keyAlias=...
storeFile=my-release-key.keystore   # อยู่ใน android/app/
```
ถ้าไม่มีไฟล์นี้ ระบบจะ fallback ไปใช้ debug signing สำหรับ build release โดยอัตโนมัติ

## การทดสอบและคุณภาพโค้ด

```bash
flutter analyze   # ผ่าน 0 issues
flutter test      # unit tests (validators)
(cd functions && npm run lint)
```
GitHub Actions (`.github/workflows/ci.yml`) รันทั้ง analyze/test/lint อัตโนมัติทุก push/PR

## ข้อจำกัดที่ทราบ (Known Limitations / Roadmap)

- รองรับ Android เท่านั้น (ยังไม่มี iOS/Web)
- ยังไม่มีฟีเจอร์ลืมรหัสผ่าน / ยืนยันอีเมล
- Play Integrity ต้องติดตั้งแอปผ่าน Google Play เพื่อให้ได้ token ที่ผ่านการตรวจสอบ (การทดสอบบน emulator/APK ติดตั้งเองใช้ debug provider + token ที่ลงทะเบียนไว้)
- โค้ดหน้าหลัก (`lib/main.dart`) ยังรวม UI/state ไว้ในไฟล์เดียว — แผนถัดไปคือแยกเป็น feature modules และเพิ่ม test coverage

## License
All rights reserved — ดูรายละเอียดในไฟล์ [LICENSE](LICENSE)
(สงวนลิขสิทธิ์ ใช้เพื่อการดู/ประเมินผลงานเท่านั้น)
