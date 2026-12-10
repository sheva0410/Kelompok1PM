from django.db import models
from django.contrib.auth.models import AbstractUser

# Urutan 9 sensor MQ. Dipakai ulang oleh serializer, export CSV, dan listener.
SENSORS = ["mq2", "mq3", "mq4", "mq5", "mq6", "mq8", "mq9", "mq135", "mq136"]


# 1. Pengguna
class User(AbstractUser):
    class Role(models.TextChoices):
        WARGA = "warga", "Warga"
        PENGELOLA = "pengelola", "Pengelola"
        ADMIN = "admin", "Admin"

    role = models.CharField(max_length=20, choices=Role.choices, default=Role.WARGA)
    email = models.EmailField(unique=True)

    def __str__(self):
        return f"{self.username} ({self.role})"


# 2. Node pemantau di lapangan (dulu Spot)
class Node(models.Model):
    node_id = models.CharField(max_length=4, primary_key=True)  # "N1".."N4"
    nama = models.CharField(max_length=100)
    lokasi = models.CharField(max_length=200, blank=True)
    pos_x = models.FloatField(default=0)  # posisi pada denah
    pos_y = models.FloatField(default=0)
    aktif = models.BooleanField(default=True)
    # R0 sembilan sensor (kOhm) yang dicatat admin dari Serial Monitor ESP32; hanya catatan,
    # karena perangkat mengirim Rs/R0 dan menghitung R0 sendiri
    r0 = models.JSONField(null=True, blank=True)
    r0_at = models.DateTimeField(null=True, blank=True)

    def __str__(self):
        return f"{self.node_id} - {self.nama}"


# 3. Satu pembacaan dari satu node (dulu SensorLog)
class Reading(models.Model):
    class Level(models.IntegerChoices):
        # Disimpan sebagai angka. Teks label sama dengan model K-Means (Normal/Sedang/Tinggi).
        NORMAL = 0, "Normal"
        SEDANG = 1, "Sedang"
        TINGGI = 2, "Tinggi"

    node = models.ForeignKey(Node, on_delete=models.CASCADE, related_name="readings")
    seq = models.PositiveIntegerField()  # nomor urut pesan, untuk packet loss
    waktu = models.DateTimeField()  # waktu pembacaan dari alat (NTP)

    # 9 sensor MQ, resistance ratio (Rs/R0)
    mq2 = models.FloatField()
    mq3 = models.FloatField()
    mq4 = models.FloatField()
    mq5 = models.FloatField()
    mq6 = models.FloatField()
    mq8 = models.FloatField()
    mq9 = models.FloatField()
    mq135 = models.FloatField()
    mq136 = models.FloatField()

    # DHT22
    suhu = models.FloatField(null=True, blank=True)  # °C
    kelembapan = models.FloatField(null=True, blank=True)  # %RH

    # Hasil K-Means, diisi listener (issue #26)
    level = models.IntegerField(choices=Level.choices, null=True, blank=True)
    # db_default: Node-RED menyimpan pembacaan tanpa kolom ini (level menyusul), jadi PostgreSQL perlu nilai bawaan
    model_ver = models.CharField(max_length=20, blank=True, default='', db_default='')

    class Meta:
        ordering = ["-waktu"]
        constraints = [
            models.UniqueConstraint(fields=["node", "seq"], name="uniq_reading_node_seq"),
        ]
        indexes = [models.Index(fields=["node", "waktu"])]

    def __str__(self):
        return f"{self.node_id} #{self.seq} - {self.waktu}"


# 4. Laporan bau dari warga
class Report(models.Model):
    class Status(models.TextChoices):
        BARU = "baru", "Baru"
        DIPROSES = "diproses", "Diproses"
        SELESAI = "selesai", "Selesai"

    user = models.ForeignKey(User, on_delete=models.CASCADE, related_name="reports")
    node = models.ForeignKey(Node, on_delete=models.SET_NULL, null=True, blank=True, related_name="reports")
    tingkat_dirasakan = models.IntegerField(choices=Reading.Level.choices)
    description = models.TextField()
    image = models.ImageField(upload_to="laporan_img/", null=True, blank=True)
    status = models.CharField(max_length=10, choices=Status.choices, default=Status.BARU)
    handled_by = models.ForeignKey(
        User, on_delete=models.SET_NULL, null=True, blank=True, related_name="handled_reports"
    )
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["-created_at"]

    def __str__(self):
        return f"Laporan {self.user.username} - {self.node_id or 'tanpa node'}"


# 5. Jawaban kuesioner SUS (UAT)
class SusResponse(models.Model):
    kode = models.CharField(max_length=50)  # nama atau kode partisipan
    peran = models.CharField(max_length=50)
    platform = models.CharField(max_length=50, default="Dashboard web")
    answers = models.JSONField()  # 10 angka 1..5
    score = models.FloatField()  # 0..100, rumus Lampiran F
    by = models.ForeignKey(User, on_delete=models.SET_NULL, null=True, blank=True, related_name="sus_responses")
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["created_at"]

    def __str__(self):
        return f"SUS {self.kode} - {self.score}"
