/*
 * SMART-TPS — klien API.
 *
 * Setiap fungsi di objek `Api` memanggil satu endpoint backend Django (web/backend/monitor/api.py).
 * Halaman lain hanya memanggil `Api.*`. Alamat backend diatur lewat js/config.js; kosong berarti
 * satu alamat dengan halaman ini (cara deploy dengan Caddy, cloud/README.md).
 *
 * Kesalahan dilempar sebagai Error dengan penanda: auth (sesi habis), forbidden, notFound,
 * network (server tidak terjangkau), dan fields (pesan per isian formulir).
 */
(function () {
  "use strict";

  var MIN = 60000;
  var OFFLINE_MS = 180000; // NFR-05: node tanpa data > 180 detik = tidak aktif
  var MAX_RANGE_MS = 7 * 24 * 60 * MIN; // batas rentang riwayat per permintaan
  var SESSION_KEY = "smarttps_session";
  var BASE = String(window.SMARTTPS_API || "").replace(/\/+$/, "");

  // Urutan sama dengan kolom mq2..mq136 di backend
  var SENSORS = [
    { k: "mq2", n: "MQ-2", g: "LPG, asap" },
    { k: "mq3", n: "MQ-3", g: "Alkohol" },
    { k: "mq4", n: "MQ-4", g: "Metana (CH₄)" },
    { k: "mq5", n: "MQ-5", g: "LPG, gas alam" },
    { k: "mq6", n: "MQ-6", g: "LPG, butana" },
    { k: "mq8", n: "MQ-8", g: "Hidrogen (H₂)" },
    { k: "mq9", n: "MQ-9", g: "CO" },
    { k: "mq135", n: "MQ-135", g: "NH₃, CO₂" },
    { k: "mq136", n: "MQ-136", g: "H₂S" }
  ];

  /* ---------- sesi ---------- */
  function getSession() { try { return JSON.parse(localStorage.getItem(SESSION_KEY) || "null"); } catch (e) { return null; } }
  function setSession(s) { try { if (s) localStorage.setItem(SESSION_KEY, JSON.stringify(s)); else localStorage.removeItem(SESSION_KEY); } catch (e) { /* abaikan */ } }

  /* ---------- permintaan ---------- */
  function sessionError() { return Object.assign(new Error("Sesi berakhir. Silakan masuk lagi."), { auth: true }); }

  function send(method, path, payload, asText) {
    var s = getSession(), headers = { Accept: asText ? "*/*" : "application/json" };
    if (payload !== undefined) headers["Content-Type"] = "application/json";
    if (s && s.token) headers.Authorization = "Token " + s.token;
    return fetch(BASE + path, { method: method, headers: headers, body: payload === undefined ? undefined : JSON.stringify(payload) }).then(function (res) {
      if (res.ok) return res.status === 204 ? null : (asText ? res.text() : res.json());
      return res.json().catch(function () { return null; }).then(function (data) {
        var err = new Error((data && data.detail) || "Permintaan gagal (" + res.status + ").");
        if (data && data.fields) err.fields = data.fields;
        if (res.status === 401) err.auth = true;
        if (res.status === 403) err.forbidden = true;
        if (res.status === 404) err.notFound = true;
        throw err;
      });
    }, function () {
      throw Object.assign(new Error("Server tidak merespons. Periksa koneksi, lalu coba lagi."), { network: true });
    });
  }
  function get(path) { return send("GET", path); }
  function qs(obj) {
    return Object.keys(obj).filter(function (k) { return obj[k] !== undefined && obj[k] !== ""; })
      .map(function (k) { return k + "=" + encodeURIComponent(obj[k]); }).join("&");
  }
  function withPhotoUrl(r) { if (r && r.photo) r.photo = BASE + r.photo; return r; }

  // Lampiran F: ganjil (skor − 1), genap (5 − skor), jumlah × 2,5 → 0–100
  function susScore(ans) {
    var sum = 0;
    for (var i = 0; i < 10; i++) sum += i % 2 === 0 ? ans[i] - 1 : 5 - ans[i];
    return sum * 2.5;
  }

  /* ---------- API ---------- */
  var Api = {
    SENSORS: SENSORS,
    OFFLINE_MS: OFFLINE_MS,
    MAX_RANGE_MS: MAX_RANGE_MS,

    // POST /api/auth/login → { token, username, role }
    login: function (username, password) {
      return send("POST", "/api/auth/login", { username: username.trim(), password: password }).then(function (r) {
        setSession({ token: r.token, username: r.username });
        return { username: r.username, role: r.role };
      });
    },
    // POST /api/auth/register → akun Warga baru
    register: function (data) { return send("POST", "/api/auth/register", { username: data.username, email: data.email, password: data.password }); },
    // GET /api/auth/profile
    profile: function () { return getSession() ? get("/api/auth/profile") : Promise.reject(sessionError()); },
    // POST /api/auth/logout
    logout: function () {
      var done = function () { setSession(null); };
      return (getSession() ? send("POST", "/api/auth/logout") : Promise.resolve()).then(done, done);
    },

    // GET /api/status → status TPS gabungan dan tingkat tiap node
    getStatus: function () { return get("/api/status"); },
    // GET /api/nodes/{id}/readings?from=&to= (waktu dalam milidetik)
    getReadings: function (id, fromT, toT) { return get("/api/nodes/" + encodeURIComponent(id) + "/readings?" + qs({ from: fromT, to: toT })); },
    // GET /api/notifications?hours=
    getNotifications: function (hours) { return get("/api/notifications?" + qs({ hours: hours })); },

    // GET /api/reports (pengelola: semua, warga: miliknya)
    getReports: function () { return get("/api/reports").then(function (list) { return list.map(withPhotoUrl); }); },
    // POST /api/reports
    createReport: function (data) {
      return send("POST", "/api/reports", { felt: data.felt, node: data.node || null, text: data.text, photo: data.photo || null }).then(withPhotoUrl);
    },
    // PATCH /api/reports/{id}
    updateReport: function (id, status) { return send("PATCH", "/api/reports/" + id, { status: status }).then(withPhotoUrl); },

    // GET /api/nodes
    getNodes: function () { return get("/api/nodes"); },
    // POST /api/nodes → daftarkan node baru (NFR-07: tanpa mengubah kode server)
    addNode: function (data) { return send("POST", "/api/nodes", { id: data.id, nama: data.nama, x: data.x, y: data.y }); },
    // PUT /api/nodes/{id} → ubah nama lokasi
    updateNode: function (id, data) { return send("PUT", "/api/nodes/" + encodeURIComponent(id), { nama: data.nama }); },
    // DELETE /api/nodes/{id}
    deleteNode: function (id) { return send("DELETE", "/api/nodes/" + encodeURIComponent(id)); },
    // PUT /api/nodes/{id} → posisi pada denah
    saveNodePositions: function (list) {
      return Promise.all(list.map(function (p) { return send("PUT", "/api/nodes/" + encodeURIComponent(p.id), { x: p.x, y: p.y }); }));
    },
    // PUT /api/nodes/{id}/r0 → sembilan nilai R0 (kΩ) yang dicatat admin dari Serial Monitor ESP32
    saveR0: function (id, values) { return send("PUT", "/api/nodes/" + encodeURIComponent(id) + "/r0", { r0: values }); },
    // DELETE /api/nodes/{id}/readings (hapus histori, khusus admin)
    deleteReadings: function (id) { return send("DELETE", "/api/nodes/" + encodeURIComponent(id) + "/readings"); },

    // GET /api/export?node=&from=&to= → teks CSV (pengelola dan admin)
    exportCsv: function (id, fromT, toT) {
      var path = "/api/export?" + qs({ node: id, from: new Date(fromT).toISOString(), to: new Date(toT).toISOString() });
      return send("GET", path, undefined, true).then(function (text) {
        var stamp = function (t) { var d = new Date(t); return d.getFullYear() + String(d.getMonth() + 1).padStart(2, "0") + String(d.getDate()).padStart(2, "0") + "-" + String(d.getHours()).padStart(2, "0") + String(d.getMinutes()).padStart(2, "0"); };
        return { name: "histori_" + id + "_" + stamp(fromT) + "_" + stamp(toT) + ".csv", text: text, rows: Math.max(0, text.split("\n").filter(Boolean).length - 1) };
      });
    },

    // GET /api/accounts
    getAccounts: function () { return get("/api/accounts"); },
    // POST /api/accounts → akun pengelola/admin baru
    addAccount: function (data) { return send("POST", "/api/accounts", { username: data.username, email: data.email, password: data.password, role: data.role }); },
    // DELETE /api/accounts/{username}
    deleteAccount: function (username) { return send("DELETE", "/api/accounts/" + encodeURIComponent(username)); },

    // PUT /api/auth/password
    changePassword: function (oldP, newP) { return send("PUT", "/api/auth/password", { old: oldP, "new": newP }); },
    // PUT /api/auth/profile → ubah email
    updateEmail: function (email) { return send("PUT", "/api/auth/profile", { email: email }); },

    // POST /api/sus → satu jawaban kuesioner SUS (Lampiran E)
    submitSus: function (data) { return send("POST", "/api/sus", { kode: data.kode, peran: data.peran, platform: data.platform, answers: data.answers }); },
    // GET /api/sus (rekap, khusus admin)
    getSusResponses: function () { return get("/api/sus"); },
    // DELETE /api/sus/{id}
    deleteSus: function (id) { return send("DELETE", "/api/sus/" + id); },
    susScore: susScore,

    // Pita "simulasi gangguan server" di ui.js dulu dipakai versi data contoh; sekarang tidak pernah aktif
    mock: { getSimError: function () { return false; }, setSimError: function () { } }
  };

  window.Api = Api;
})();
