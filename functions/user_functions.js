const {onCall, HttpsError} = require("firebase-functions/v2/https");
const {defineSecret} = require("firebase-functions/params");
const admin = require("firebase-admin");

admin.initializeApp();

const db = () => admin.firestore();
const EMAIL_RE = /^[^@\s]+@[^@\s]+\.[^@\s]+$/;
const VALID_ROLES = ["member", "admin"];

/**
 * Every callable in this file requires a signed-in admin.
 * Admin status is read from Firestore (Users/{uid}.role == "admin") so the
 * client can never grant itself privileges.
 * @param {object} request Callable request object.
 * @return {Promise<string>} The caller's uid.
 */
async function requireAdmin(request) {
  if (!request.auth) {
    throw new HttpsError("unauthenticated", "ต้องเข้าสู่ระบบก่อน");
  }
  const snap = await db().collection("Users").doc(request.auth.uid).get();
  if (!snap.exists || snap.get("role") !== "admin") {
    throw new HttpsError("permission-denied", "ต้องเป็นผู้ดูแลระบบเท่านั้น");
  }
  return request.auth.uid;
}

// สร้างผู้ใช้ (admin เท่านั้น)
exports.createUserAccount = onCall(
    {enforceAppCheck: true},
    async (request) => {
      await requireAdmin(request);

      const {email, password, role = "member", name = ""} = request.data || {};

      if (typeof email !== "string" || !EMAIL_RE.test(email)) {
        throw new HttpsError("invalid-argument", "อีเมลไม่ถูกต้อง");
      }
      if (typeof password !== "string" || password.length < 6) {
        throw new HttpsError(
            "invalid-argument",
            "รหัสผ่านต้องมีอย่างน้อย 6 ตัวอักษร",
        );
      }
      if (!VALID_ROLES.includes(role)) {
        throw new HttpsError("invalid-argument", "role ไม่ถูกต้อง");
      }

      try {
        const userRecord = await admin.auth().createUser({
          email,
          password,
          displayName: typeof name === "string" && name.trim() ?
              name.trim() :
              undefined,
        });

        await db().collection("Users").doc(userRecord.uid).set({
          email,
          name: typeof name === "string" ? name.trim() : "",
          role,
          createdAt: admin.firestore.FieldValue.serverTimestamp(),
        });

        return {message: "User created successfully", uid: userRecord.uid};
      } catch (error) {
        if (error instanceof HttpsError) throw error;
        console.error("createUserAccount failed", error);
        throw new HttpsError("internal", "ไม่สามารถสร้างผู้ใช้ได้");
      }
    },
);

// ลบผู้ใช้ (admin เท่านั้น และห้ามลบตัวเอง)
exports.deleteUserAccount = onCall(
    {enforceAppCheck: true},
    async (request) => {
      const callerUid = await requireAdmin(request);
      const {uid} = request.data || {};

      if (typeof uid !== "string" || !uid) {
        throw new HttpsError("invalid-argument", "UID is required");
      }
      if (uid === callerUid) {
        throw new HttpsError(
            "failed-precondition",
            "ไม่สามารถลบบัญชีของตัวเองได้",
        );
      }

      try {
        await admin.auth().deleteUser(uid);
      } catch (error) {
        // User may already be removed from Auth; still clean up Firestore.
        if (error.code !== "auth/user-not-found") {
          console.error("deleteUserAccount failed", error);
          throw new HttpsError("internal", "ไม่สามารถลบผู้ใช้ได้");
        }
      }

      await db().collection("Users").doc(uid).delete();
      return {message: "User deleted successfully"};
    },
);

// อัปเดทอีเมล/ชื่อ/role ของผู้ใช้ (admin เท่านั้น)
exports.updateUserEmail = onCall(
    {enforceAppCheck: true},
    async (request) => {
      await requireAdmin(request);

      const {uid, email, name, role} = request.data || {};

      if (typeof uid !== "string" || !uid) {
        throw new HttpsError("invalid-argument", "UID is required");
      }
      if (typeof email !== "string" || !EMAIL_RE.test(email)) {
        throw new HttpsError("invalid-argument", "อีเมลไม่ถูกต้อง");
      }
      if (role !== undefined && !VALID_ROLES.includes(role)) {
        throw new HttpsError("invalid-argument", "role ไม่ถูกต้อง");
      }

      try {
        await admin.auth().updateUser(uid, {
          email,
          displayName: typeof name === "string" && name.trim() ?
              name.trim() :
              undefined,
        });
      } catch (error) {
        if (error.code === "auth/email-already-exists") {
          throw new HttpsError("already-exists", "อีเมลนี้ถูกใช้แล้ว");
        }
        console.error("updateUserEmail failed", error);
        throw new HttpsError("internal", "ไม่สามารถอัปเดตอีเมลได้");
      }

      const userUpdate = {email};
      if (typeof name === "string") userUpdate.name = name.trim();
      if (role !== undefined) userUpdate.role = role;
      await db().collection("Users").doc(uid).set(userUpdate, {merge: true});

      return {message: "User updated successfully"};
    },
);

// สร้างเส้นทางด้วย Routes API (คีย์เก็บเป็น secret ฝั่งเซิร์ฟเวอร์ ไม่ฝังในแอป)
const routesApiKey = defineSecret("ROUTES_API_KEY");

exports.getRoutePolyline = onCall(
    {secrets: [routesApiKey], enforceAppCheck: true},
    async (request) => {
      await requireAdmin(request);

      const {origin, destination, intermediates} = request.data || {};

      const toLatLng = (p) => {
        if (
          !p ||
      typeof p.latitude !== "number" ||
      typeof p.longitude !== "number" ||
      !Number.isFinite(p.latitude) ||
      !Number.isFinite(p.longitude) ||
      p.latitude < -90 ||
      p.latitude > 90 ||
      p.longitude < -180 ||
      p.longitude > 180
        ) {
          return null;
        }
        return {
          location: {latLng: {latitude: p.latitude, longitude: p.longitude}},
        };
      };

      const originLoc = toLatLng(origin);
      const destLoc = toLatLng(destination);
      if (!originLoc || !destLoc) {
        throw new HttpsError(
            "invalid-argument",
            "พิกัดต้นทาง/ปลายทางไม่ถูกต้อง",
        );
      }

      const intermediateInput =
        Array.isArray(intermediates) ? intermediates : [];
      if (intermediateInput.length > 20) {
        throw new HttpsError(
            "invalid-argument",
            "จำนวน waypoints มากเกินไป (สูงสุด 20)",
        );
      }
      const intermediateLocs = intermediateInput.map(toLatLng);
      if (intermediateLocs.some((loc) => loc === null)) {
        throw new HttpsError("invalid-argument", "พิกัด waypoints ไม่ถูกต้อง");
      }

      let apiKey = "";
      try {
        apiKey = routesApiKey.value();
      } catch (e) {
        apiKey = process.env.ROUTES_API_KEY || "";
      }
      if (!apiKey) {
        throw new HttpsError(
            "failed-precondition",
            "ยังไม่ได้ตั้งค่า ROUTES_API_KEY สำหรับสร้างเส้นทาง",
        );
      }

      let response;
      try {
        response = await fetch(
            "https://routes.googleapis.com/directions/v2:computeRoutes",
            {
              method: "POST",
              headers: {
                "Content-Type": "application/json",
                "X-Goog-Api-Key": apiKey,
                "X-Goog-FieldMask": "routes.polyline.encodedPolyline",
              },
              body: JSON.stringify({
                origin: originLoc,
                destination: destLoc,
                intermediates: intermediateLocs,
                travelMode: "DRIVE",
                polylineEncoding: "ENCODED_POLYLINE",
              }),
            },
        );
      } catch (error) {
        console.error("Routes API request failed", error);
        throw new HttpsError(
            "unavailable",
            "ไม่สามารถเชื่อมต่อ Routes API ได้",
        );
      }

      if (!response.ok) {
        console.error(
            "Routes API error",
            response.status,
            await response.text(),
        );
        throw new HttpsError(
            "internal",
            `Routes API error (${response.status})`,
        );
      }

      const json = await response.json();
      const route = json && json.routes && json.routes[0];
      const encoded =
        route && route.polyline && route.polyline.encodedPolyline;
      if (!encoded) {
        throw new HttpsError("not-found", "ไม่พบเส้นทางระหว่างจุดที่เลือก");
      }

      return {encodedPolyline: encoded};
    });
