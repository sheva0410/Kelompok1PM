"""Pelatihan K-Means untuk latih ulang (tahap 7). Isi fungsi train() adalah bagian tim AI.

Kontrak yang dipakai retrain.py:
  train(X) -> (scaler, kmeans, label_map, metrics)
  X         pandas.DataFrame berkolom FEATURE_NAMES (urutan ini juga urutan masukan model)
  scaler    StandardScaler yang di-fit dengan X (feature_names_in_ harus FEATURE_NAMES)
  kmeans    KMeans yang di-fit dengan X hasil scaler
  label_map {nomor cluster: 'Normal' | 'Sedang' | 'Tinggi'}
  metrics   dict angka, dicatat ke MLflow

Isi sementara meniru model V2 dari branch ragil (notebook V2 belum ada di repo): StandardScaler,
lalu KMeans k=3, n_init=10, random_state=0. Penamaan cluster: urutan jarak centroid ke titik
"udara bersih" (ln(Rs/R0) = 0 untuk semua sensor, suhu dan kelembapan rata-rata), terdekat = Normal.
Notebook 02 memakai jarak ke rata-rata menit 1-60, tetapi data lapangan tidak punya menit,
jadi aturan penamaan ini harus dikonfirmasi tim AI.
"""
import numpy as np
import pandas as pd
from sklearn.cluster import KMeans
from sklearn.metrics import davies_bouldin_score, silhouette_score
from sklearn.preprocessing import StandardScaler

SENSORS = ['MQ135', 'MQ136', 'MQ2', 'MQ3', 'MQ4', 'MQ5', 'MQ6', 'MQ8', 'MQ9']
FEATURE_NAMES = [f'lr_{s}' for s in SENSORS] + ['Temperature', 'Humidity']  # sama dengan model V2
LEVELS = ['Normal', 'Sedang', 'Tinggi']
K = 3
SEED = 0


def train(X):
    scaler = StandardScaler().fit(X)
    Z = scaler.transform(X)
    km = KMeans(n_clusters=K, n_init=10, random_state=SEED).fit(Z)

    clean = pd.DataFrame([[0.0] * len(SENSORS) + list(scaler.mean_[len(SENSORS):])], columns=FEATURE_NAMES)
    dist = np.linalg.norm(km.cluster_centers_ - scaler.transform(clean)[0], axis=1)
    label_map = {int(c): LEVELS[i] for i, c in enumerate(np.argsort(dist))}

    levels = [label_map[c] for c in km.labels_]
    metrics = {
        'n_samples': len(X),
        # silhouette dihitung dari sampel 10.000 titik supaya tetap cepat untuk data besar
        'silhouette': float(silhouette_score(Z, km.labels_, sample_size=min(len(Z), 10_000), random_state=SEED)),
        'davies_bouldin': float(davies_bouldin_score(Z, km.labels_)),
        'inertia': float(km.inertia_),
        **{f'n_{name.lower()}': levels.count(name) for name in LEVELS},
    }
    return scaler, km, label_map, metrics
