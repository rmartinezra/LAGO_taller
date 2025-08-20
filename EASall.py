#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Análisis completo de CORSIKA .sec:
- Histogramas de p² por especie y total (curva extra)
- Conteo de partículas vs tiempo t
- Dispersión 3D en x', y', t
- Distribuciones angulares θ en grados por especie (μ±, e±, γ)
"""

import os
import argparse
import numpy as np
import pandas as pd
import matplotlib.pyplot as plt
from mpl_toolkits.mplot3d import Axes3D

ID2NAME = {
    1:  "gamma",
    2:  "e+",
    3:  "e-",
    5:  "mu+",
    6:  "mu-",
}

COLS = ["CorsikaId", "px", "py", "pz", "xprime", "yprime", "t",
        "shower_id", "prm_id", "prm_energy", "prm_theta", "prm_phi"]

def load_data(path):
    df = pd.read_csv(path, comment="#", delim_whitespace=True, header=None, names=COLS, engine="python")
    for c in COLS:
        df[c] = pd.to_numeric(df[c], errors="coerce")
    df = df.dropna(subset=["CorsikaId", "px", "py", "pz", "xprime", "yprime", "t"])
    df["name"] = df["CorsikaId"].astype(int).map(ID2NAME).fillna("other")
    df["p2"] = df["px"]**2 + df["py"]**2 + df["pz"]**2
    df = df[df["p2"] > 0]
    return df

def plot_p2_histograms(df, outdir, nbins=80, min_count=10):
    p2 = df["p2"].to_numpy()
    p2min = np.nextafter(0, 1) if np.min(p2) <= 0 else np.min(p2)
    bins = np.logspace(np.log10(p2min), np.log10(np.max(p2)), nbins)

    # Por especie + total como línea negra
    plt.figure(figsize=(9,6))
    for name, sub in df.groupby("name"):
        if len(sub) < min_count: continue
        h, edges = np.histogram(sub["p2"], bins=bins)
        centers = 0.5*(edges[1:] + edges[:-1])
        plt.step(centers, h, where="mid", label=f"{name} (n={len(sub)})", lw=1)

    # Agrega total como línea negra
    h_total, edges_total = np.histogram(p2, bins=bins)
    centers_total = 0.5*(edges_total[1:] + edges_total[:-1])
    plt.step(centers_total, h_total, where="mid", label="total", lw=2.0, color="black", linestyle="--")

    plt.xscale("log"); plt.yscale("log")
    plt.xlabel(r"$p^2 \; [(\mathrm{GeV}/c)^2]$")
    plt.ylabel("Counts per bin")
    plt.title("Overlay by species + total — $p^2$")
    plt.grid(True, which="both", ls="--", alpha=0.5)
    plt.legend()
    plt.tight_layout()
    plt.savefig(f"{outdir}/p2_overlay_by_species.png", dpi=220)
    plt.close()

def plot_counts_vs_time(df, outdir):
    c = df.groupby("t").size().reset_index(name="count").sort_values("t")
    for logy in [False, True]:
        plt.figure(figsize=(9,5.5))
        if logy:
            plt.semilogy(c["t"], c["count"], marker="o", ms=2)
            plt.ylabel("Particles (log scale)")
            name = "counts_vs_t_log.png"
        else:
            plt.plot(c["t"], c["count"], marker="o", ms=2)
            plt.ylabel("Particles")
            name = "counts_vs_t.png"
        plt.xlabel("t [arb. units]")
        plt.title("Particle counts vs t")
        plt.grid(True, ls="--", alpha=0.5)
        plt.tight_layout()
        plt.savefig(f"{outdir}/{name}", dpi=180)
        plt.close()

def plot_3d(df, outdir, max_points=60000):
    sample = df.sample(min(len(df), max_points), random_state=42)
    fig = plt.figure(figsize=(10, 7))
    ax = fig.add_subplot(111, projection="3d")

    for ids, label in [([5,6], "muons (μ±)"), ([2,3], "electrons (e±)"), ([1], "gammas (γ)")]: 
        mask = sample["CorsikaId"].isin(ids)
        ax.scatter(sample.loc[mask,"xprime"], sample.loc[mask,"yprime"], sample.loc[mask,"t"],
                   s=2, alpha=0.35, label=label)

    ax.set_xlabel("x' [cm]"); ax.set_ylabel("y' [cm]"); ax.set_zlabel("t")
    ax.set_title("3D scatter: x', y', t")
    ax.legend(loc="upper left")
    plt.tight_layout()
    plt.savefig(f"{outdir}/scatter3d_species_groups.png", dpi=220)
    plt.close()

def plot_theta_distributions(df, outdir):
    species = {
        "mu±": [5, 6],
        "e±": [2, 3],
        "γ": [1],
    }

    plt.figure(figsize=(9,6))
    bins = np.linspace(0, 180, 90)  # en grados

    for label, ids in species.items():
        mask = df["CorsikaId"].isin(ids)
        p = df.loc[mask, ["px", "py", "pz"]].to_numpy()
        norm = np.linalg.norm(p, axis=1)
        valid = norm > 0
        cos_theta = np.clip(-p[valid,2] / norm[valid], -1.0, 1.0)
        theta_deg = np.degrees(np.arccos(cos_theta))
        if len(theta_deg) == 0:
            continue
        plt.hist(theta_deg, bins=bins, histtype="step", label=f"{label} (n={len(theta_deg)})", lw=1.5, density=True)

    plt.xlabel(r"$\theta$ [degrees]")
    plt.ylabel("Normalized counts")
    plt.title("Angular distribution by species (0° = downward)")
    plt.grid(True, ls="--", alpha=0.5)
    plt.legend()
    plt.tight_layout()
    plt.savefig(f"{outdir}/theta_distribution_by_species.png", dpi=220)
    plt.close()

def main():
    parser = argparse.ArgumentParser(description="Unified EAS Analysis")
    parser.add_argument("-i", "--input", required=True, help="Ruta al archivo .sec")
    parser.add_argument("-o", "--outdir", default="EAS_analysis_output", help="Carpeta de salida")
    args = parser.parse_args()

    os.makedirs(args.outdir, exist_ok=True)
    df = load_data(args.input)

    plot_p2_histograms(df, args.outdir)
    plot_counts_vs_time(df, args.outdir)
    plot_3d(df, args.outdir)

    print(f"Análisis completo guardado en: {args.outdir}")

if __name__ == "__main__":
    main()
