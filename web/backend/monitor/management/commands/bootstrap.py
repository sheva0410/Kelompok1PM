"""Menyiapkan data awal setelah migrate: node N1 sampai N4, akun admin, dan izin baca Grafana.

Aman dijalankan berulang. Akun admin hanya dibuat bila WEB_ADMIN_PASSWORD diisi dan belum ada admin.
"""
import os

from django.core.management.base import BaseCommand
from django.db import connection

from monitor.models import Node, User


class Command(BaseCommand):
    help = 'Node awal N1-N4, akun admin pertama, dan izin baca-saja untuk Grafana'

    def handle(self, *args, **options):
        for i in range(1, 5):
            Node.objects.get_or_create(node_id=f'N{i}', defaults={'nama': f'Node {i}'})

        password = os.environ.get('WEB_ADMIN_PASSWORD')
        if password and not User.objects.filter(role=User.Role.ADMIN).exists():
            User.objects.create_user(username=os.environ.get('WEB_ADMIN_USERNAME', 'admin'),
                                     email=os.environ.get('WEB_ADMIN_EMAIL', 'admin@smarttps.local'),
                                     password=password, role=User.Role.ADMIN, is_staff=True, is_superuser=True)
            self.stdout.write('akun admin dibuat')

        # Grafana membaca data sensor lewat akun baca-saja (cloud/postgres/02-grafana-user.sh).
        # Tabel akun dan laporan sengaja tidak diberi izin.
        if connection.vendor == 'postgresql':
            with connection.cursor() as cur:
                cur.execute("SELECT 1 FROM pg_roles WHERE rolname = 'grafana'")
                if cur.fetchone():
                    cur.execute('GRANT SELECT ON monitor_node, monitor_reading TO grafana')
                    self.stdout.write('izin baca Grafana diberikan')
