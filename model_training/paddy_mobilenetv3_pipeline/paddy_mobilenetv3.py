#!/usr/bin/env python3
"""
Paddy Doctor Disease Classification Pipeline

End-to-end pipeline:
1) EDA and visualizations
2) Data preprocessing and augmentation
3) MobileNetV3Large training (feature extraction + fine-tuning)
4) Evaluation (report, confusion matrix, misclassifications, Grad-CAM)
5) TFLite conversion and verification
6) Flutter integration guide generation
7) Requirements file generation and output checks
"""

from __future__ import annotations

import os
os.environ["TF_CPP_MIN_LOG_LEVEL"] = "2"

import random
import shutil
import time
import warnings
import json
import site
import sys
from pathlib import Path
from typing import Dict, Iterable, List, Optional, Sequence, Tuple

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import numpy as np
import pandas as pd
import seaborn as sns
from PIL import Image, ImageFile
from sklearn.metrics import classification_report, confusion_matrix
from sklearn.model_selection import train_test_split
from sklearn.utils.class_weight import compute_class_weight


def _discover_pip_cuda_lib_dirs() -> List[str]:
    lib_dirs: List[str] = []
    for sp in site.getsitepackages():
        nvidia_root = Path(sp) / "nvidia"
        if not nvidia_root.exists():
            continue

        for child in sorted(nvidia_root.iterdir()):
            lib_dir = child / "lib"
            if lib_dir.exists():
                lib_dirs.append(str(lib_dir))
    return lib_dirs


def _ensure_cuda_ld_library_path_before_tf_import() -> None:
    # LD_LIBRARY_PATH must be correct before TensorFlow loads CUDA libraries.
    if __name__ != "__main__":
        return
    if os.environ.get("PADDY_CUDA_REEXEC_DONE") == "1":
        return

    cuda_lib_dirs = _discover_pip_cuda_lib_dirs()
    if not cuda_lib_dirs:
        return

    existing = os.environ.get("LD_LIBRARY_PATH", "")
    existing_parts = [p for p in existing.split(":") if p]
    missing_parts = [p for p in cuda_lib_dirs if p not in existing_parts]
    if not missing_parts:
        return

    new_env = os.environ.copy()
    new_env["LD_LIBRARY_PATH"] = ":".join(cuda_lib_dirs + existing_parts)
    new_env["PADDY_CUDA_REEXEC_DONE"] = "1"

    print("Re-launching process with CUDA runtime library paths configured...")
    os.execvpe(sys.executable, [sys.executable] + sys.argv, new_env)


_ensure_cuda_ld_library_path_before_tf_import()

import tensorflow as tf
print(tf.__version__)


# ── CONFIG ────────────────────────────────────────────────────────────────────
SEED = 42
IMG_SIZE = (224, 224)
BATCH_SIZE = 32
EPOCHS_PHASE1 = 20
EPOCHS_PHASE2 = 30
DATA_DIR = (Path(__file__).resolve().parent.parent / "dataset" / "Rice_Leaf_Diease").resolve()
SKIP_TRAINING_IF_BEST_MODEL_EXISTS = False
REQUIRE_GPU = True

SAMPLE_IMAGE_STATS_COUNT = 500
REPRESENTATIVE_DATASET_COUNT = 100

SCRIPT_DIR = Path(__file__).resolve().parent
OUTPUT_DIR = SCRIPT_DIR


def _resolve_dataset_subdir(base_dir: Path, candidates: Sequence[str]) -> Optional[Path]:
    for name in candidates:
        candidate = base_dir / name
        if candidate.exists() and candidate.is_dir():
            return candidate
    return None


TRAIN_CSV_PATH = DATA_DIR / "train.csv"
TRAIN_IMAGES_DIR = _resolve_dataset_subdir(DATA_DIR, ["train_images", "train"])
TEST_IMAGES_DIR = _resolve_dataset_subdir(DATA_DIR, ["test_images", "test"])

PLOTS_DIR = OUTPUT_DIR / "plots"
MODELS_DIR = OUTPUT_DIR / "models"
SAVED_MODEL_ROOT_DIR = OUTPUT_DIR / "saved_model"
SAVED_MODEL_DIR = SAVED_MODEL_ROOT_DIR / "paddy_mobilenetv3"
TFLITE_DIR = OUTPUT_DIR / "tflite"
LOGS_DIR = OUTPUT_DIR / "logs"

PHASE1_MODEL_PATH = MODELS_DIR / "best_phase1.keras"
PHASE2_MODEL_PATH = MODELS_DIR / "best_phase2.keras"
PHASE1_LOG_PATH = LOGS_DIR / "phase1_training.csv"
PHASE2_LOG_PATH = LOGS_DIR / "phase2_training.csv"

TFLITE_FLOAT32_PATH = TFLITE_DIR / "paddy_mobilenetv3_float32.tflite"
TFLITE_DYNAMIC_PATH = TFLITE_DIR / "paddy_mobilenetv3_dynamic_quant.tflite"
TFLITE_INT8_PATH = TFLITE_DIR / "paddy_mobilenetv3_int8.tflite"
LABELS_TXT_PATH = TFLITE_DIR / "labels.txt"
LABEL_MAP_JSON_PATH = TFLITE_DIR / "label_map_class_to_index.json"
FLUTTER_MD_PATH = OUTPUT_DIR / "FLUTTER_INTEGRATION.md"
REQUIREMENTS_PATH = OUTPUT_DIR / "requirements.txt"
# ─────────────────────────────────────────────────────────────────────────────


warnings.filterwarnings("ignore")
ImageFile.LOAD_TRUNCATED_IMAGES = True

random.seed(SEED)
np.random.seed(SEED)
tf.random.set_seed(SEED)

sns.set_theme(style="whitegrid")

try:
    RESAMPLE_BILINEAR = Image.Resampling.BILINEAR
except AttributeError:
    RESAMPLE_BILINEAR = getattr(Image, "BILINEAR", 2)


def print_section(title: str) -> None:
    print("\n" + "=" * 60)
    print(title)
    print("=" * 60)


def configure_gpu() -> None:
    print_section("ENVIRONMENT")
    print(f"TensorFlow version: {tf.__version__}")

    gpus = tf.config.list_physical_devices("GPU")
    if not gpus:
        msg = (
            "No GPU detected by TensorFlow. "
            "Check CUDA library setup and rerun in the project .venv."
        )
        if REQUIRE_GPU:
            raise RuntimeError(msg)
        print(msg)
        print("Pipeline will continue on CPU because REQUIRE_GPU=False.")
        return

    print(f"Detected {len(gpus)} GPU(s):")
    for idx, gpu in enumerate(gpus, start=1):
        print(f"  {idx}. {gpu.name}")

    for gpu in gpus:
        try:
            tf.config.experimental.set_memory_growth(gpu, True)
        except RuntimeError as exc:
            print(f"Could not set memory growth for {gpu.name}: {exc}")


def ensure_output_structure() -> None:
    for directory in [
        OUTPUT_DIR,
        PLOTS_DIR,
        MODELS_DIR,
        SAVED_MODEL_ROOT_DIR,
        TFLITE_DIR,
        LOGS_DIR,
    ]:
        directory.mkdir(parents=True, exist_ok=True)


def load_image_rgb(path: str, target_size: Optional[Tuple[int, int]] = None, scale01: bool = False) -> np.ndarray:
    with Image.open(path) as img:
        img = img.convert("RGB")
        if target_size is not None:
            img = img.resize(target_size, RESAMPLE_BILINEAR)
        arr = np.asarray(img, dtype=np.float32)
    if scale01:
        arr = arr / 255.0
    return arr


def load_train_dataframe() -> pd.DataFrame:
    if TRAIN_IMAGES_DIR is None or not TRAIN_IMAGES_DIR.exists():
        raise FileNotFoundError(
            "Training image directory not found. Expected one of: "
            f"{DATA_DIR / 'train_images'} or {DATA_DIR / 'train'}"
        )

    train_image_root = TRAIN_IMAGES_DIR

    if TRAIN_CSV_PATH.exists():
        train_df = pd.read_csv(TRAIN_CSV_PATH)

        required_cols = {"image_id", "label"}
        missing_cols = required_cols - set(train_df.columns)
        if missing_cols:
            raise ValueError(f"Missing required columns in train.csv: {sorted(missing_cols)}")

        if "variety" not in train_df.columns:
            train_df["variety"] = np.nan
        if "age" not in train_df.columns:
            train_df["age"] = np.nan

        train_df["image_id"] = train_df["image_id"].astype(str)
        train_df["label"] = train_df["label"].astype(str)

        train_df["image_path"] = train_df.apply(
            lambda r: str(train_image_root / str(r["label"]) / str(r["image_id"])),
            axis=1,
        )

        missing_files = (~train_df["image_path"].map(lambda p: Path(p).exists())).sum()
        if missing_files > 0:
            print(f"Warning: {missing_files} images listed in train.csv are missing from disk.")

        print(f"Loaded training metadata from: {TRAIN_CSV_PATH}")
        return train_df

    print("train.csv not found. Building dataframe from train folder structure.")

    image_extensions = {
        ".jpg",
        ".jpeg",
        ".png",
        ".bmp",
        ".webp",
        ".tif",
        ".tiff",
        ".jfif",
    }

    class_dirs = sorted([d for d in train_image_root.iterdir() if d.is_dir()])
    if not class_dirs:
        raise ValueError(f"No class directories found in: {train_image_root}")

    rows: List[Dict[str, object]] = []
    for class_dir in class_dirs:
        class_name = class_dir.name
        for img_path in sorted(class_dir.rglob("*")):
            if not img_path.is_file() or img_path.suffix.lower() not in image_extensions:
                continue
            rows.append(
                {
                    "image_id": img_path.name,
                    "label": class_name,
                    "variety": np.nan,
                    "age": np.nan,
                    "image_path": str(img_path),
                }
            )

    if not rows:
        raise ValueError(
            f"No image files found in class folders under: {train_image_root}. "
            "Supported extensions: jpg, jpeg, png, bmp, webp, tif, tiff, jfif"
        )

    train_df = pd.DataFrame(rows)
    print(f"Built training dataframe from folders: {train_image_root}")
    return train_df


def print_dataset_metadata(train_df: pd.DataFrame) -> None:
    print("Train dataframe shape:", train_df.shape)
    print("\nTrain dataframe dtypes:")
    print(train_df.dtypes)

    print("\nTrain dataframe head(10):")
    print(train_df.head(10))

    print("\nTrain dataframe describe(include='all'):")
    print(train_df.describe(include="all"))

    print("\nMissing values per column:")
    print(train_df.isna().sum())

    duplicate_rows = train_df.duplicated().sum()
    print(f"\nDuplicate rows: {duplicate_rows}")


def plot_class_distribution(train_df: pd.DataFrame) -> pd.Series:
    class_counts = train_df["label"].value_counts().sort_values(ascending=False)
    total = len(train_df)

    fig, ax = plt.subplots(figsize=(12, 6))
    sns.barplot(
        x=class_counts.values,
        y=class_counts.index,
        orient="h",
        palette="viridis",
        ax=ax,
    )

    for i, count in enumerate(class_counts.values):
        pct = 100.0 * count / total
        ax.text(
            count + max(class_counts.values) * 0.01,
            i,
            f"{count} ({pct:.2f}%)",
            va="center",
            fontsize=9,
        )

    ax.set_title("Class Distribution (Train)")
    ax.set_xlabel("Sample Count")
    ax.set_ylabel("Class")
    fig.tight_layout()
    fig.savefig(PLOTS_DIR / "01_class_distribution.png", dpi=300, bbox_inches="tight")
    plt.close("all")

    imbalance_ratio = class_counts.max() / class_counts.min()
    print(f"Class imbalance ratio (max/min): {imbalance_ratio:.4f}")
    return class_counts


def plot_sample_grid(train_df: pd.DataFrame, class_names: Sequence[str]) -> None:
    rows = 5
    cols = len(class_names)

    class_to_paths = {
        cls: train_df.loc[train_df["label"] == cls, "image_path"].tolist() for cls in class_names
    }

    rng = np.random.default_rng(SEED)
    fig, axes = plt.subplots(rows, cols, figsize=(2.2 * cols, 2.2 * rows))

    for r in range(rows):
        for c, cls in enumerate(class_names):
            ax = axes[r, c]
            paths = class_to_paths.get(cls, [])
            if not paths:
                ax.text(0.5, 0.5, "No image", ha="center", va="center")
                ax.axis("off")
                continue

            chosen_path = str(rng.choice(paths))
            try:
                img = load_image_rgb(chosen_path)
                ax.imshow(img.astype(np.uint8))
            except Exception as exc:
                ax.text(0.5, 0.5, f"Error\n{exc}", ha="center", va="center", fontsize=8)

            if r == 0:
                ax.set_title(cls, fontsize=9)
            ax.axis("off")

    fig.suptitle("Random Samples per Class (5x10)", fontsize=14)
    fig.tight_layout(rect=[0, 0, 1, 0.97])
    fig.savefig(PLOTS_DIR / "02_sample_grid.png", dpi=250, bbox_inches="tight")
    plt.close("all")


def plot_image_statistics(train_df: pd.DataFrame, class_names: Sequence[str]) -> None:
    sample_n = min(SAMPLE_IMAGE_STATS_COUNT, len(train_df))
    sample_df = train_df.sample(n=sample_n, random_state=SEED).reset_index(drop=True)

    widths: List[int] = []
    heights: List[int] = []
    aspect_ratios: List[float] = []
    file_sizes_kb: List[float] = []
    rgb_rows: List[Dict[str, float]] = []

    for _, row in sample_df.iterrows():
        img_path = row["image_path"]
        try:
            img = load_image_rgb(img_path)
            h, w = img.shape[:2]
            widths.append(int(w))
            heights.append(int(h))
            aspect_ratios.append(float(w) / float(h) if h > 0 else np.nan)

            file_sizes_kb.append(Path(img_path).stat().st_size / 1024.0)

            rgb_rows.append(
                {
                    "label": row["label"],
                    "R": float(img[:, :, 0].mean()),
                    "G": float(img[:, :, 1].mean()),
                    "B": float(img[:, :, 2].mean()),
                }
            )
        except Exception as exc:
            print(f"[Image Stats] Skipping {img_path}: {exc}")

    mean_rgb_df = (
        pd.DataFrame(rgb_rows)
        .groupby("label")[["R", "G", "B"]]
        .mean()
        .reindex(class_names)
    )

    fig, axes = plt.subplots(2, 2, figsize=(16, 10))

    axes[0, 0].hist(widths, bins=30, alpha=0.65, label="Width")
    axes[0, 0].hist(heights, bins=30, alpha=0.65, label="Height")
    axes[0, 0].set_title("Width/Height Distribution")
    axes[0, 0].set_xlabel("Pixels")
    axes[0, 0].set_ylabel("Count")
    axes[0, 0].legend()

    axes[0, 1].hist(aspect_ratios, bins=30, color="teal", alpha=0.8)
    axes[0, 1].set_title("Aspect Ratio Distribution (W/H)")
    axes[0, 1].set_xlabel("Aspect Ratio")
    axes[0, 1].set_ylabel("Count")

    sns.heatmap(
        mean_rgb_df,
        annot=True,
        fmt=".1f",
        cmap="mako",
        cbar=True,
        ax=axes[1, 0],
    )
    axes[1, 0].set_title("Mean RGB per Class")
    axes[1, 0].set_xlabel("Channel")
    axes[1, 0].set_ylabel("Class")

    axes[1, 1].hist(file_sizes_kb, bins=30, color="slateblue", alpha=0.8)
    axes[1, 1].set_title("File Size Distribution")
    axes[1, 1].set_xlabel("File Size (KB)")
    axes[1, 1].set_ylabel("Count")

    fig.tight_layout()
    fig.savefig(PLOTS_DIR / "03_image_stats.png", dpi=300, bbox_inches="tight")
    plt.close("all")


def plot_pixel_intensity(train_df: pd.DataFrame, class_names: Sequence[str]) -> None:
    fig, ax = plt.subplots(figsize=(12, 7))
    colors = sns.color_palette("tab10", n_colors=len(class_names))

    for idx, cls in enumerate(class_names):
        class_df = train_df[train_df["label"] == cls]
        running_hist = np.zeros(256, dtype=np.float64)
        valid_count = 0

        for img_path in class_df["image_path"].tolist():
            try:
                with Image.open(img_path) as img:
                    gray = np.asarray(img.convert("L"), dtype=np.uint8)
                hist, _ = np.histogram(gray, bins=256, range=(0, 256), density=True)
                running_hist += hist
                valid_count += 1
            except Exception as exc:
                print(f"[Pixel Histogram] Skipping {img_path}: {exc}")

        if valid_count == 0:
            continue

        mean_hist = running_hist / valid_count
        ax.plot(
            np.arange(256),
            mean_hist,
            label=cls,
            color=colors[idx],
            alpha=0.4,
            linewidth=2.0,
        )

    ax.set_title("Mean Pixel Intensity Histogram per Class")
    ax.set_xlabel("Pixel Intensity")
    ax.set_ylabel("Density")
    ax.legend(fontsize=8, ncol=2)
    fig.tight_layout()
    fig.savefig(PLOTS_DIR / "04_pixel_intensity.png", dpi=300, bbox_inches="tight")
    plt.close("all")


def plot_variety_age_analysis(train_df: pd.DataFrame, class_names: Sequence[str]) -> None:
    plot_df = train_df.copy()
    if "age" in plot_df.columns:
        plot_df["age_numeric"] = pd.to_numeric(plot_df["age"], errors="coerce")
    else:
        plot_df["age_numeric"] = np.nan

    if "variety" in plot_df.columns:
        variety_series = plot_df["variety"].dropna().astype(str).str.strip()
        variety_series = variety_series[variety_series != ""]
    else:
        variety_series = pd.Series(dtype=str)

    fig, axes = plt.subplots(1, 2, figsize=(20, 8))

    if not variety_series.empty:
        variety_df = plot_df.loc[variety_series.index].copy()
        variety_df["variety"] = variety_series
        variety_label = pd.crosstab(variety_df["variety"], variety_df["label"])
        variety_label = variety_label.loc[variety_label.sum(axis=1).sort_values(ascending=False).index]

        variety_label.plot(
            kind="bar",
            stacked=True,
            colormap="tab20",
            ax=axes[0],
            width=0.85,
        )
        axes[0].set_title("Class Distribution by Variety")
        axes[0].set_xlabel("Variety")
        axes[0].set_ylabel("Sample Count")
        axes[0].tick_params(axis="x", rotation=60)
        axes[0].legend(title="Label", fontsize=7, title_fontsize=8, bbox_to_anchor=(1.02, 1), loc="upper left")
    else:
        axes[0].axis("off")
        axes[0].text(
            0.5,
            0.5,
            "No 'variety' metadata available\nfor this dataset",
            ha="center",
            va="center",
            fontsize=12,
        )
        axes[0].set_title("Class Distribution by Variety")

    age_df = plot_df.dropna(subset=["age_numeric"])
    if len(age_df) > 0:
        sns.violinplot(
            data=age_df,
            x="label",
            y="age_numeric",
            order=class_names,
            inner="quartile",
            cut=0,
            palette="Set3",
            ax=axes[1],
        )
        axes[1].set_title("Age Distribution per Class")
        axes[1].set_xlabel("Class")
        axes[1].set_ylabel("Age")
        axes[1].tick_params(axis="x", rotation=45)
    else:
        axes[1].axis("off")
        axes[1].text(
            0.5,
            0.5,
            "No numeric 'age' metadata available\nfor this dataset",
            ha="center",
            va="center",
            fontsize=12,
        )
        axes[1].set_title("Age Distribution per Class")

    fig.tight_layout()
    fig.savefig(PLOTS_DIR / "05_variety_age_analysis.png", dpi=300, bbox_inches="tight")
    plt.close("all")


def plot_variety_label_heatmap(train_df: pd.DataFrame) -> None:
    fig, ax = plt.subplots(figsize=(14, 10))

    if "variety" in train_df.columns:
        variety_series = train_df["variety"].dropna().astype(str).str.strip()
        variety_series = variety_series[variety_series != ""]
    else:
        variety_series = pd.Series(dtype=str)

    if not variety_series.empty:
        variety_df = train_df.loc[variety_series.index].copy()
        variety_df["variety"] = variety_series
        variety_label = pd.crosstab(variety_df["variety"], variety_df["label"])
        sns.heatmap(variety_label, cmap="YlGnBu", linewidths=0.2, linecolor="white", ax=ax)
        ax.set_xlabel("Label")
        ax.set_ylabel("Variety")
    else:
        ax.axis("off")
        ax.text(
            0.5,
            0.5,
            "No 'variety' metadata available\nfor co-occurrence heatmap",
            ha="center",
            va="center",
            fontsize=12,
        )

    ax.set_title("Variety x Label Co-occurrence Heatmap")
    fig.tight_layout()
    fig.savefig(PLOTS_DIR / "06_variety_label_heatmap.png", dpi=300, bbox_inches="tight")
    plt.close("all")


def compute_and_print_eda_summary(train_df: pd.DataFrame, class_names: Sequence[str]) -> pd.DataFrame:
    rows = []
    total = len(train_df)

    for cls in class_names:
        cls_df = train_df[train_df["label"] == cls]
        count = len(cls_df)
        pct_share = 100.0 * count / total if total > 0 else 0.0

        areas: List[int] = []
        widths: List[int] = []
        heights: List[int] = []
        dims: List[Tuple[int, int]] = []
        for img_path in cls_df["image_path"].tolist():
            try:
                with Image.open(img_path) as img:
                    w, h = img.size
                dims.append((w, h))
                areas.append(w * h)
                widths.append(w)
                heights.append(h)
            except Exception as exc:
                print(f"[EDA Summary] Skipping {img_path}: {exc}")

        if areas:
            min_idx = int(np.argmin(areas))
            max_idx = int(np.argmax(areas))
            min_size_str = f"{dims[min_idx][0]}x{dims[min_idx][1]}"
            max_size_str = f"{dims[max_idx][0]}x{dims[max_idx][1]}"
            mean_size = f"{np.mean(widths):.1f}x{np.mean(heights):.1f}"
        else:
            min_size_str = "NA"
            max_size_str = "NA"
            mean_size = "NA"

        rows.append(
            {
                "class_name": cls,
                "count": count,
                "%_share": pct_share,
                "min_img_size": min_size_str,
                "max_img_size": max_size_str,
                "mean_img_size": mean_size,
            }
        )

    summary_df = pd.DataFrame(rows)
    print("\nEDA Summary Table")
    print(
        summary_df.to_string(
            index=False,
            float_format=lambda x: f"{x:.2f}",
        )
    )
    return summary_df


def run_part1_eda(train_df: pd.DataFrame, class_names: Sequence[str]) -> pd.DataFrame:
    print_section("PART 1 — EXPLORATORY DATA ANALYSIS")

    print("\n[1.1] Dataset Loading & Metadata")
    print_dataset_metadata(train_df)

    print("\n[1.2] Class Distribution")
    plot_class_distribution(train_df)

    print("\n[1.3] 5x10 Image Grid")
    plot_sample_grid(train_df, class_names)

    print("\n[1.4] Image Statistics")
    plot_image_statistics(train_df, class_names)

    print("\n[1.5] Pixel Intensity Analysis")
    plot_pixel_intensity(train_df, class_names)

    print("\n[1.6] Variety & Age Analysis")
    plot_variety_age_analysis(train_df, class_names)

    print("\n[1.7] Variety x Label Heatmap")
    plot_variety_label_heatmap(train_df)

    print("\n[1.8] EDA Summary")
    summary_df = compute_and_print_eda_summary(train_df, class_names)
    return summary_df


def print_split_distribution(df: pd.DataFrame, class_names: Sequence[str], split_name: str) -> None:
    counts = df["label"].value_counts().reindex(class_names).fillna(0).astype(int)
    pcts = (counts / len(df) * 100.0).round(2)
    split_table = pd.DataFrame({"count": counts, "%": pcts})
    print(f"\n{split_name} distribution:")
    print(split_table.to_string())


def build_augmentation_pipeline() -> tf.keras.Sequential:
    aug_layers: List[tf.keras.layers.Layer] = [
        tf.keras.layers.RandomFlip("horizontal_and_vertical"),
        tf.keras.layers.RandomRotation(0.15),
        tf.keras.layers.RandomZoom(0.1),
        tf.keras.layers.RandomContrast(0.1),
    ]

    if hasattr(tf.keras.layers, "RandomBrightness"):
        aug_layers.append(tf.keras.layers.RandomBrightness(0.1))
        print("RandomBrightness layer added.")
    else:
        print("RandomBrightness is not available in this TensorFlow version; skipping.")

    return tf.keras.Sequential(aug_layers, name="train_augmentation")


def build_tf_datasets(
    train_df: pd.DataFrame,
    val_df: pd.DataFrame,
    num_classes: int,
    augmenter: tf.keras.Sequential,
) -> Tuple[tf.data.Dataset, tf.data.Dataset]:
    autotune = tf.data.AUTOTUNE
    rescaler = tf.keras.layers.Rescaling(1.0 / 255.0)

    train_paths = train_df["image_path"].astype(str).values
    train_labels = train_df["label_idx"].astype(np.int32).values
    val_paths = val_df["image_path"].astype(str).values
    val_labels = val_df["label_idx"].astype(np.int32).values

    def decode_resize(path: tf.Tensor, label: tf.Tensor) -> Tuple[tf.Tensor, tf.Tensor]:
        img = tf.io.read_file(path)
        img = tf.image.decode_image(img, channels=3, expand_animations=False)
        img.set_shape([None, None, 3])
        img = tf.image.resize(img, IMG_SIZE)
        img = tf.cast(img, tf.float32)
        one_hot = tf.one_hot(label, depth=num_classes)
        return img, one_hot

    def train_map(img: tf.Tensor, label: tf.Tensor) -> Tuple[tf.Tensor, tf.Tensor]:
        img = augmenter(img, training=True)
        img = rescaler(img)
        return img, label

    def val_map(img: tf.Tensor, label: tf.Tensor) -> Tuple[tf.Tensor, tf.Tensor]:
        img = rescaler(img)
        return img, label

    train_ds = tf.data.Dataset.from_tensor_slices((train_paths, train_labels))
    train_ds = train_ds.map(decode_resize, num_parallel_calls=autotune)
    train_ds = train_ds.map(train_map, num_parallel_calls=autotune)
    train_ds = train_ds.cache().shuffle(buffer_size=1000, seed=SEED, reshuffle_each_iteration=True).batch(BATCH_SIZE).prefetch(autotune)

    val_ds = tf.data.Dataset.from_tensor_slices((val_paths, val_labels))
    val_ds = val_ds.map(decode_resize, num_parallel_calls=autotune)
    val_ds = val_ds.map(val_map, num_parallel_calls=autotune)
    val_ds = val_ds.cache().batch(BATCH_SIZE).prefetch(autotune)

    return train_ds, val_ds


def compute_and_print_class_weights(train_df: pd.DataFrame, num_classes: int, class_names: Sequence[str]) -> Dict[int, float]:
    y = train_df["label_idx"].values
    classes = np.arange(num_classes)
    weights = compute_class_weight(class_weight="balanced", classes=classes, y=y)
    class_weight_dict = {int(cls_idx): float(w) for cls_idx, w in zip(classes, weights)}

    print("\nComputed class weights:")
    for idx, weight in class_weight_dict.items():
        print(f"  {idx:2d} ({class_names[idx]}): {weight:.6f}")
    return class_weight_dict


def run_part2_preprocessing(
    train_df: pd.DataFrame,
    class_names: Sequence[str],
) -> Tuple[pd.DataFrame, pd.DataFrame, tf.data.Dataset, tf.data.Dataset, Dict[int, float], Dict[str, int]]:
    print_section("PART 2 — DATA PREPROCESSING & AUGMENTATION")

    class_to_idx = {cls: idx for idx, cls in enumerate(class_names)}
    work_df = train_df.copy()
    work_df["label_idx"] = work_df["label"].map(class_to_idx).astype(int)

    print("\n[2.1] Stratified 80/20 split")
    train_split_df, val_split_df = train_test_split(
        work_df,
        test_size=0.2,
        random_state=SEED,
        stratify=work_df["label_idx"],
    )
    train_split_df = train_split_df.reset_index(drop=True)
    val_split_df = val_split_df.reset_index(drop=True)

    print_split_distribution(train_split_df, class_names, "Train")
    print_split_distribution(val_split_df, class_names, "Validation")

    print("\n[2.2] TFLite image input size:", IMG_SIZE[0], "x", IMG_SIZE[1], "x 3")

    print("\n[2.3] Building augmentation pipeline")
    augmenter = build_augmentation_pipeline()

    print("\n[2.4] Computing class weights")
    class_weight_dict = compute_and_print_class_weights(train_split_df, len(class_names), class_names)

    print("\n[2.5] Building tf.data pipelines")
    train_ds, val_ds = build_tf_datasets(train_split_df, val_split_df, len(class_names), augmenter)

    return train_split_df, val_split_df, train_ds, val_ds, class_weight_dict, class_to_idx


def build_mobilenetv3_model(num_classes: int) -> Tuple[tf.keras.Model, tf.keras.Model]:
    inputs = tf.keras.Input(shape=(IMG_SIZE[0], IMG_SIZE[1], 3), name="input_image")

    base_model = tf.keras.applications.MobileNetV3Large(
        input_shape=(IMG_SIZE[0], IMG_SIZE[1], 3),
        include_top=False,
        weights="imagenet",
        minimalistic=False,
        include_preprocessing=False,
    )
    base_model.trainable = False

    x = base_model(inputs, training=False)
    x = tf.keras.layers.GlobalAveragePooling2D()(x)
    x = tf.keras.layers.BatchNormalization()(x)
    x = tf.keras.layers.Dense(256, activation="hard_swish")(x)
    x = tf.keras.layers.Dropout(0.3)(x)
    x = tf.keras.layers.Dense(128, activation="hard_swish")(x)
    x = tf.keras.layers.Dropout(0.2)(x)
    outputs = tf.keras.layers.Dense(num_classes, activation="softmax")(x)

    model = tf.keras.Model(inputs=inputs, outputs=outputs, name="paddy_mobilenetv3")
    return model, base_model


def plot_training_curves(history: tf.keras.callbacks.History, save_path: Path, phase_name: str) -> None:
    hist = history.history
    epochs = np.arange(1, len(hist.get("loss", [])) + 1)

    fig, axes = plt.subplots(1, 3, figsize=(18, 5))

    axes[0].plot(epochs, hist.get("loss", []), label="train_loss", marker="o")
    axes[0].plot(epochs, hist.get("val_loss", []), label="val_loss", marker="o")
    axes[0].set_title(f"{phase_name}: Loss")
    axes[0].set_xlabel("Epoch")
    axes[0].set_ylabel("Loss")
    axes[0].legend()

    axes[1].plot(epochs, hist.get("accuracy", []), label="train_acc", marker="o")
    axes[1].plot(epochs, hist.get("val_accuracy", []), label="val_acc", marker="o")
    axes[1].set_title(f"{phase_name}: Accuracy")
    axes[1].set_xlabel("Epoch")
    axes[1].set_ylabel("Accuracy")
    axes[1].legend()

    axes[2].plot(epochs, hist.get("top3_acc", []), label="train_top3", marker="o")
    axes[2].plot(epochs, hist.get("val_top3_acc", []), label="val_top3", marker="o")
    axes[2].set_title(f"{phase_name}: Top-3 Accuracy")
    axes[2].set_xlabel("Epoch")
    axes[2].set_ylabel("Top-3 Accuracy")
    axes[2].legend()

    fig.tight_layout()
    fig.savefig(save_path, dpi=300, bbox_inches="tight")
    plt.close("all")


def find_mobilenet_base_model(model: tf.keras.Model) -> tf.keras.Model:
    for layer in model.layers:
        if isinstance(layer, tf.keras.Model) and "mobilenetv3" in layer.name.lower():
            return layer
    raise ValueError("Could not locate MobileNetV3 base model inside full model.")


def run_part3_training(
    train_ds: tf.data.Dataset,
    val_ds: tf.data.Dataset,
    class_weight_dict: Dict[int, float],
    num_classes: int,
) -> None:
    print_section("PART 3 — MODEL: MobileNetV3 (TFLite-Optimized)")

    model, base_model = build_mobilenetv3_model(num_classes)

    print("\n[3.1] Base model summary (frozen)")
    base_model.summary()

    print("\n[3.2/3.3] Full model summary")
    model.summary()

    print("\n[3.4] Phase 1 training (feature extraction)")
    base_model.trainable = False

    model.compile(
        optimizer=tf.keras.optimizers.Adam(learning_rate=1e-3),
        loss=tf.keras.losses.CategoricalCrossentropy(label_smoothing=0.1),
        metrics=[
            "accuracy",
            tf.keras.metrics.TopKCategoricalAccuracy(k=3, name="top3_acc"),
        ],
    )

    callbacks_phase1 = [
        tf.keras.callbacks.ModelCheckpoint(
            filepath=str(PHASE1_MODEL_PATH),
            save_best_only=True,
            monitor="val_accuracy",
            mode="max",
            verbose=1,
        ),
        tf.keras.callbacks.EarlyStopping(
            patience=5,
            restore_best_weights=True,
            monitor="val_accuracy",
            mode="max",
            verbose=1,
        ),
        tf.keras.callbacks.ReduceLROnPlateau(
            factor=0.5,
            patience=3,
            min_lr=1e-6,
            monitor="val_loss",
            verbose=1,
        ),
        tf.keras.callbacks.CSVLogger(str(PHASE1_LOG_PATH)),
    ]

    history_phase1 = model.fit(
        train_ds,
        validation_data=val_ds,
        epochs=EPOCHS_PHASE1,
        callbacks=callbacks_phase1,
        class_weight=class_weight_dict,
        verbose=1,
    )
    plot_training_curves(history_phase1, PLOTS_DIR / "07_phase1_training_curves.png", "Phase 1")

    print("\n[3.5] Phase 2 training (fine-tuning)")
    if PHASE1_MODEL_PATH.exists():
        model = tf.keras.models.load_model(str(PHASE1_MODEL_PATH))

    base_model = find_mobilenet_base_model(model)
    base_model.trainable = True

    for layer in base_model.layers[:-40]:
        layer.trainable = False
    for layer in base_model.layers[-40:]:
        if isinstance(layer, tf.keras.layers.BatchNormalization):
            layer.trainable = False

    model.compile(
        optimizer=tf.keras.optimizers.Adam(learning_rate=1e-5),
        loss=tf.keras.losses.CategoricalCrossentropy(label_smoothing=0.1),
        metrics=[
            "accuracy",
            tf.keras.metrics.TopKCategoricalAccuracy(k=3, name="top3_acc"),
        ],
    )

    callbacks_phase2 = [
        tf.keras.callbacks.ModelCheckpoint(
            filepath=str(PHASE2_MODEL_PATH),
            save_best_only=True,
            monitor="val_accuracy",
            mode="max",
            verbose=1,
        ),
        tf.keras.callbacks.EarlyStopping(
            patience=7,
            restore_best_weights=True,
            verbose=1,
        ),
        tf.keras.callbacks.ReduceLROnPlateau(
            factor=0.3,
            patience=3,
            min_lr=1e-7,
            monitor="val_loss",
            verbose=1,
        ),
        tf.keras.callbacks.CSVLogger(str(PHASE2_LOG_PATH)),
    ]

    history_phase2 = model.fit(
        train_ds,
        validation_data=val_ds,
        epochs=EPOCHS_PHASE2,
        callbacks=callbacks_phase2,
        class_weight=class_weight_dict,
        verbose=1,
    )
    plot_training_curves(history_phase2, PLOTS_DIR / "08_phase2_training_curves.png", "Phase 2")


def plot_confusion_matrix_normalized(
    y_true: np.ndarray,
    y_pred: np.ndarray,
    class_names: Sequence[str],
) -> np.ndarray:
    cm_norm = confusion_matrix(
        y_true,
        y_pred,
        labels=np.arange(len(class_names)),
        normalize="true",
    )

    fig, ax = plt.subplots(figsize=(10, 8))
    sns.heatmap(
        cm_norm * 100.0,
        annot=True,
        fmt=".1f",
        cmap="Blues",
        xticklabels=class_names,
        yticklabels=class_names,
        ax=ax,
    )
    ax.set_xlabel("Predicted")
    ax.set_ylabel("True")
    ax.set_title("Normalized Confusion Matrix (%)")
    fig.tight_layout()
    fig.savefig(PLOTS_DIR / "09_confusion_matrix.png", dpi=300, bbox_inches="tight")
    plt.close("all")

    return cm_norm


def plot_per_class_accuracy(cm_norm: np.ndarray, class_names: Sequence[str]) -> pd.DataFrame:
    per_class_acc = np.diag(cm_norm)
    acc_df = pd.DataFrame(
        {
            "class": list(class_names),
            "accuracy": per_class_acc,
        }
    ).sort_values("accuracy", ascending=True)

    fig, ax = plt.subplots(figsize=(10, 6))
    norm = plt.Normalize(vmin=acc_df["accuracy"].min(), vmax=acc_df["accuracy"].max())
    colors = plt.cm.RdYlGn(norm(acc_df["accuracy"].values))

    ax.barh(acc_df["class"], acc_df["accuracy"] * 100.0, color=colors)
    ax.set_xlabel("Accuracy (%)")
    ax.set_ylabel("Class")
    ax.set_title("Per-Class Accuracy (Ascending)")

    for i, value in enumerate(acc_df["accuracy"].values * 100.0):
        ax.text(value + 0.3, i, f"{value:.1f}%", va="center", fontsize=9)

    fig.tight_layout()
    fig.savefig(PLOTS_DIR / "10_per_class_accuracy.png", dpi=300, bbox_inches="tight")
    plt.close("all")

    return acc_df


def plot_misclassified_samples(
    val_df: pd.DataFrame,
    y_true: np.ndarray,
    y_pred: np.ndarray,
    y_prob: np.ndarray,
    class_names: Sequence[str],
) -> None:
    mis_idx = np.where(y_true != y_pred)[0]

    fig, axes = plt.subplots(4, 5, figsize=(20, 14))
    axes = axes.flatten()

    if len(mis_idx) == 0:
        for ax in axes:
            ax.axis("off")
        fig.suptitle("No misclassified samples found", fontsize=14)
        fig.tight_layout()
        fig.savefig(PLOTS_DIR / "11_misclassified_samples.png", dpi=300, bbox_inches="tight")
        plt.close("all")
        return

    pred_conf = y_prob[np.arange(len(y_prob)), y_pred]
    ranked_mis_idx = mis_idx[np.argsort(pred_conf[mis_idx])[::-1]]
    top_k = ranked_mis_idx[:20]

    for plot_idx in range(20):
        ax = axes[plot_idx]
        ax.axis("off")

        if plot_idx >= len(top_k):
            continue

        sample_idx = int(top_k[plot_idx])
        row = val_df.iloc[sample_idx]
        img_path = row["image_path"]

        try:
            image = load_image_rgb(img_path)
            ax.imshow(image.astype(np.uint8))
            true_lbl = class_names[int(y_true[sample_idx])]
            pred_lbl = class_names[int(y_pred[sample_idx])]
            conf = float(pred_conf[sample_idx])
            ax.set_title(f"T: {true_lbl}\nP: {pred_lbl} ({conf:.3f})", fontsize=9)
        except Exception as exc:
            ax.text(0.5, 0.5, f"Error\n{exc}", ha="center", va="center", fontsize=8)

    fig.suptitle("Top 20 Most Confident Misclassifications", fontsize=16)
    fig.tight_layout(rect=[0, 0, 1, 0.97])
    fig.savefig(PLOTS_DIR / "11_misclassified_samples.png", dpi=300, bbox_inches="tight")
    plt.close("all")


def find_last_conv_layer_name(base_model: tf.keras.Model) -> str:
    for layer in reversed(base_model.layers):
        if isinstance(layer, (tf.keras.layers.Conv2D, tf.keras.layers.DepthwiseConv2D)):
            return layer.name
    raise ValueError("Could not find a convolutional layer in MobileNetV3 base model.")


def _as_tensor_list(value: object) -> List[tf.Tensor]:
    if value is None:
        return []
    if isinstance(value, (list, tuple)):
        return [v for v in value if isinstance(v, tf.Tensor)]
    if isinstance(value, tf.Tensor):
        return [value]
    return []


def _find_connected_output_tensor(full_model: tf.keras.Model, layer: tf.keras.layers.Layer) -> tf.Tensor:
    """
    Select a layer output tensor that is connected to full_model.inputs.
    This avoids graph mismatch errors for nested Functional models.
    """
    sample_input = tf.zeros((1, IMG_SIZE[0], IMG_SIZE[1], 3), dtype=tf.float32)
    candidate_tensors: List[tf.Tensor] = []

    inbound_nodes = getattr(layer, "_inbound_nodes", [])
    for node in reversed(inbound_nodes):
        node_outputs = getattr(node, "output_tensors", None)
        candidate_tensors.extend(_as_tensor_list(node_outputs))

    candidate_tensors.extend(_as_tensor_list(getattr(layer, "output", None)))

    # Remove duplicates while preserving order.
    seen = set()
    unique_candidates: List[tf.Tensor] = []
    for tensor in candidate_tensors:
        tensor_id = id(tensor)
        if tensor_id in seen:
            continue
        seen.add(tensor_id)
        unique_candidates.append(tensor)

    last_exc: Optional[Exception] = None
    for tensor in unique_candidates:
        try:
            probe_model = tf.keras.Model(inputs=full_model.inputs, outputs=tensor)
            _ = probe_model(sample_input, training=False)
            return tensor
        except Exception as exc:
            last_exc = exc
            continue

    raise RuntimeError(
        f"Could not find a connected output tensor for layer '{layer.name}'. "
        f"Last probe error: {last_exc}"
    )


def make_gradcam_heatmap(
    model: tf.keras.Model,
    image_tensor: tf.Tensor,
    base_model_name: str,
    last_conv_layer_name: str,
    class_index: Optional[int] = None,
) -> np.ndarray:
    base_model = model.get_layer(base_model_name)
    conv_layer = base_model.get_layer(last_conv_layer_name)

    dummy_input = tf.zeros((1, IMG_SIZE[0], IMG_SIZE[1], 3), dtype=tf.float32)
    grad_model: Optional[tf.keras.Model] = None

    # Preferred: exact last conv layer output in the outer graph.
    try:
        conv_output_tensor = _find_connected_output_tensor(model, conv_layer)
        grad_model = tf.keras.models.Model(
            inputs=model.inputs,
            outputs=[conv_output_tensor, model.output],
        )
        _ = grad_model(dummy_input, training=False)
    except Exception as conv_exc:
        # Fallback: use connected output of the MobileNetV3 base model.
        print(f"[Grad-CAM] Last conv tensor wiring failed ({conv_exc}). Falling back to base output.")
        base_output_tensor = _find_connected_output_tensor(model, base_model)
        grad_model = tf.keras.models.Model(
            inputs=model.inputs,
            outputs=[base_output_tensor, model.output],
        )
        _ = grad_model(dummy_input, training=False)

    with tf.GradientTape() as tape:
        conv_outputs, predictions = grad_model(image_tensor, training=False)
        if class_index is None:
            class_index = int(tf.argmax(predictions[0]))
        class_channel = predictions[:, class_index]

    grads = tape.gradient(class_channel, conv_outputs)
    if grads is None:
        raise RuntimeError("Grad-CAM gradients are None. Could not compute heatmap.")

    pooled_grads = tf.reduce_mean(grads, axis=(0, 1, 2))

    conv_outputs = conv_outputs[0]
    heatmap = tf.reduce_sum(conv_outputs * pooled_grads, axis=-1)
    heatmap = tf.maximum(heatmap, 0)

    max_value = float(tf.reduce_max(heatmap).numpy())
    if max_value > 0:
        heatmap = heatmap / max_value

    heatmap = tf.expand_dims(heatmap, axis=-1)
    heatmap = tf.image.resize(heatmap, IMG_SIZE)
    return tf.squeeze(heatmap, axis=-1).numpy()


def plot_gradcam_examples(
    model: tf.keras.Model,
    val_df: pd.DataFrame,
    class_names: Sequence[str],
) -> None:
    base_model = find_mobilenet_base_model(model)
    base_model_name = base_model.name
    last_conv_layer_name = find_last_conv_layer_name(base_model)

    rng = np.random.default_rng(SEED)
    selected_rows = []

    for cls in class_names:
        cls_df = val_df[val_df["label"] == cls]
        if len(cls_df) == 0:
            continue
        idx = int(rng.integers(0, len(cls_df)))
        selected_rows.append(cls_df.iloc[idx])

    fig, axes = plt.subplots(len(selected_rows), 3, figsize=(12, 3 * max(1, len(selected_rows))))
    if len(selected_rows) == 1:
        axes = np.expand_dims(axes, axis=0)

    for row_i, row in enumerate(selected_rows):
        img_path = row["image_path"]
        cls_name = row["label"]
        cls_idx = int(row["label_idx"])

        try:
            image = load_image_rgb(img_path, target_size=IMG_SIZE, scale01=True)
            input_tensor = tf.convert_to_tensor(np.expand_dims(image, axis=0), dtype=tf.float32)

            heatmap = make_gradcam_heatmap(
                model=model,
                image_tensor=input_tensor,
                base_model_name=base_model_name,
                last_conv_layer_name=last_conv_layer_name,
                class_index=cls_idx,
            )
            heatmap = np.clip(heatmap, 0.0, 1.0)

            jet_map = plt.cm.jet(heatmap)
            jet_rgb = jet_map[:, :, :3]
            overlay = 0.6 * image + 0.4 * jet_rgb
            overlay = np.clip(overlay, 0.0, 1.0)

            axes[row_i, 0].imshow(image)
            axes[row_i, 0].set_title(f"Original\n{cls_name}")
            axes[row_i, 0].axis("off")

            axes[row_i, 1].imshow(heatmap, cmap="jet")
            axes[row_i, 1].set_title("Grad-CAM Heatmap")
            axes[row_i, 1].axis("off")

            axes[row_i, 2].imshow(overlay)
            axes[row_i, 2].set_title("Overlay")
            axes[row_i, 2].axis("off")
        except Exception as exc:
            axes[row_i, 0].axis("off")
            axes[row_i, 1].axis("off")
            axes[row_i, 2].axis("off")
            axes[row_i, 1].text(
                0.5,
                0.5,
                f"Grad-CAM failed\n{cls_name}\n{exc}",
                ha="center",
                va="center",
                fontsize=9,
            )

    fig.tight_layout()
    fig.savefig(PLOTS_DIR / "12_gradcam.png", dpi=300, bbox_inches="tight")
    plt.close("all")


def run_part4_evaluation(
    val_ds: tf.data.Dataset,
    val_df: pd.DataFrame,
    class_names: Sequence[str],
) -> Tuple[tf.keras.Model, Dict[str, float], np.ndarray, np.ndarray, np.ndarray]:
    print_section("PART 4 — EVALUATION")

    if not PHASE2_MODEL_PATH.exists():
        raise FileNotFoundError(f"Best phase-2 model not found: {PHASE2_MODEL_PATH}")

    print("\n[4.1] Loading best model and evaluating")
    best_model = tf.keras.models.load_model(str(PHASE2_MODEL_PATH))
    metrics = best_model.evaluate(val_ds, verbose=1, return_dict=True)
    print(
        f"Validation Loss: {metrics.get('loss', np.nan):.6f} | "
        f"Accuracy: {metrics.get('accuracy', np.nan):.6f} | "
        f"Top-3 Accuracy: {metrics.get('top3_acc', np.nan):.6f}"
    )

    print("\n[4.2] Classification report")
    y_prob = best_model.predict(val_ds, verbose=1)
    y_pred = np.argmax(y_prob, axis=1)
    y_true = val_df["label_idx"].to_numpy(dtype=int)

    report = classification_report(
        y_true,
        y_pred,
        labels=np.arange(len(class_names)),
        target_names=class_names,
        digits=4,
        zero_division=0,
    )
    print(report)

    print("\n[4.3] Normalized confusion matrix")
    cm_norm = plot_confusion_matrix_normalized(y_true, y_pred, class_names)

    print("\n[4.4] Per-class accuracy chart")
    _ = plot_per_class_accuracy(cm_norm, class_names)

    print("\n[4.5] Misclassification analysis")
    plot_misclassified_samples(val_df, y_true, y_pred, y_prob, class_names)

    print("\n[4.6] Grad-CAM visualization")
    try:
        plot_gradcam_examples(best_model, val_df, class_names)
    except Exception as exc:
        print(f"[WARNING] Grad-CAM visualization failed and was skipped: {exc}")

    return best_model, metrics, y_true, y_pred, y_prob


def get_path_size_mb(path: Path) -> float:
    if not path.exists():
        return float("nan")
    if path.is_file():
        return path.stat().st_size / (1024.0 * 1024.0)

    total_bytes = 0
    for file_path in path.rglob("*"):
        if file_path.is_file():
            total_bytes += file_path.stat().st_size
    return total_bytes / (1024.0 * 1024.0)


def write_labels_file(class_names: Sequence[str]) -> None:
    with open(LABELS_TXT_PATH, "w", encoding="utf-8") as f:
        f.write("\n".join(class_names))
        f.write("\n")

    class_to_index = {cls: int(i) for i, cls in enumerate(class_names)}
    with open(LABEL_MAP_JSON_PATH, "w", encoding="utf-8") as f:
        json.dump(class_to_index, f, ensure_ascii=True, indent=2)
        f.write("\n")

    print("Label order:")
    for i, cls in enumerate(class_names):
        print(f"  {i}: {cls}")
    print(f"Class->index mapping saved: {LABEL_MAP_JSON_PATH}")


def convert_keras_to_tflite(
    keras_model: tf.keras.Model,
    train_df_for_rep: pd.DataFrame,
) -> Dict[str, float]:
    sizes_mb: Dict[str, float] = {}

    print("\n[5.2] Converting float32 TFLite")
    try:
        converter = tf.lite.TFLiteConverter.from_keras_model(keras_model)
        tflite_model = converter.convert()
        TFLITE_FLOAT32_PATH.write_bytes(tflite_model)
        sizes_mb["tflite_float32"] = get_path_size_mb(TFLITE_FLOAT32_PATH)
        print(f"Saved: {TFLITE_FLOAT32_PATH}")
        print(f"Size: {sizes_mb['tflite_float32']:.4f} MB")
    except Exception as exc:
        print(f"[ERROR] Float32 TFLite conversion failed: {exc}")
        sizes_mb["tflite_float32"] = float("nan")

    print("\n[5.3] Converting dynamic-range quantized TFLite")
    try:
        converter = tf.lite.TFLiteConverter.from_keras_model(keras_model)
        converter.optimizations = [tf.lite.Optimize.DEFAULT]
        tflite_model = converter.convert()
        TFLITE_DYNAMIC_PATH.write_bytes(tflite_model)
        sizes_mb["tflite_dynamic"] = get_path_size_mb(TFLITE_DYNAMIC_PATH)
        print(f"Saved: {TFLITE_DYNAMIC_PATH}")
        print(f"Size: {sizes_mb['tflite_dynamic']:.4f} MB")
    except Exception as exc:
        print(f"[ERROR] Dynamic quantization conversion failed: {exc}")
        sizes_mb["tflite_dynamic"] = float("nan")

    print("\n[5.4] Converting full integer quantized (INT8) TFLite")
    try:
        rep_n = min(REPRESENTATIVE_DATASET_COUNT, len(train_df_for_rep))
        rep_df = train_df_for_rep.sample(n=rep_n, random_state=SEED)
        rep_paths = rep_df["image_path"].tolist()

        def representative_dataset_gen() -> Iterable[List[np.ndarray]]:
            for img_path in rep_paths:
                image = load_image_rgb(img_path, target_size=IMG_SIZE, scale01=True)
                image = np.expand_dims(image, axis=0).astype(np.float32)
                yield [image]

        converter = tf.lite.TFLiteConverter.from_keras_model(keras_model)
        converter.optimizations = [tf.lite.Optimize.DEFAULT]
        converter.representative_dataset = representative_dataset_gen
        converter.target_spec.supported_ops = [tf.lite.OpsSet.TFLITE_BUILTINS_INT8]
        converter.inference_input_type = tf.float32
        converter.inference_output_type = tf.float32

        tflite_model = converter.convert()
        TFLITE_INT8_PATH.write_bytes(tflite_model)
        sizes_mb["tflite_int8"] = get_path_size_mb(TFLITE_INT8_PATH)
        print(f"Saved: {TFLITE_INT8_PATH}")
        print(f"Size: {sizes_mb['tflite_int8']:.4f} MB")
    except Exception as exc:
        print(f"[ERROR] INT8 conversion failed: {exc}")
        sizes_mb["tflite_int8"] = float("nan")

    return sizes_mb


def _quantize_input_if_needed(x: np.ndarray, input_detail: Dict) -> np.ndarray:
    dtype = input_detail["dtype"]
    if np.issubdtype(dtype, np.floating):
        return x.astype(dtype)

    scale, zero_point = input_detail.get("quantization", (0.0, 0))
    if scale and scale > 0:
        x_q = np.round(x / scale + zero_point)
    else:
        x_q = np.round(x)

    info = np.iinfo(dtype)
    x_q = np.clip(x_q, info.min, info.max)
    return x_q.astype(dtype)


def _dequantize_output_if_needed(y: np.ndarray, output_detail: Dict) -> np.ndarray:
    dtype = output_detail["dtype"]
    if np.issubdtype(dtype, np.floating):
        return y.astype(np.float32)

    scale, zero_point = output_detail.get("quantization", (0.0, 0))
    if scale and scale > 0:
        return (y.astype(np.float32) - zero_point) * scale
    return y.astype(np.float32)


def create_tflite_interpreter_with_fallback(model_path: Path) -> tf.lite.Interpreter:
    model_name = model_path.name

    try:
        interpreter = tf.lite.Interpreter(model_path=str(model_path))
        interpreter.allocate_tensors()
        return interpreter
    except Exception as exc_default:
        print(f"[TFLite] Default runtime failed for {model_name}: {exc_default}")

    try:
        interpreter = tf.lite.Interpreter(
            model_path=str(model_path),
            experimental_delegates=[],
        )
        interpreter.allocate_tensors()
        print(f"[TFLite] {model_name}: using runtime without delegates.")
        return interpreter
    except Exception as exc_no_delegate:
        print(f"[TFLite] No-delegate runtime failed for {model_name}: {exc_no_delegate}")

    op_resolver = getattr(getattr(tf.lite, "experimental", None), "OpResolverType", None)
    if op_resolver is not None:
        try:
            interpreter = tf.lite.Interpreter(
                model_path=str(model_path),
                experimental_op_resolver_type=op_resolver.BUILTIN_REF,
            )
            interpreter.allocate_tensors()
            print(f"[TFLite] {model_name}: using BUILTIN_REF fallback runtime.")
            return interpreter
        except Exception as exc_ref:
            raise RuntimeError(
                f"Failed to create interpreter for {model_name} with all fallbacks. "
                f"BUILTIN_REF error: {exc_ref}"
            ) from exc_ref

    raise RuntimeError(
        f"Failed to create interpreter for {model_name} with all fallbacks. "
        "BUILTIN_REF resolver unavailable in this TF build."
    )


def run_tflite_batch_inference(model_path: Path, images: Sequence[np.ndarray]) -> Tuple[np.ndarray, float]:
    interpreter = create_tflite_interpreter_with_fallback(model_path)
    input_detail = interpreter.get_input_details()[0]
    output_detail = interpreter.get_output_details()[0]

    outputs = []
    times_ms: List[float] = []

    for image in images:
        x = np.expand_dims(image, axis=0).astype(np.float32)
        x = _quantize_input_if_needed(x, input_detail)

        start = time.perf_counter()
        interpreter.set_tensor(input_detail["index"], x)
        interpreter.invoke()
        y = interpreter.get_tensor(output_detail["index"])
        elapsed_ms = (time.perf_counter() - start) * 1000.0

        y = _dequantize_output_if_needed(y, output_detail)
        outputs.append(y[0])
        times_ms.append(elapsed_ms)

    return np.asarray(outputs), float(np.mean(times_ms)) if times_ms else float("nan")


def collect_preprocessed_samples(
    dataset: tf.data.Dataset,
    sample_count: int,
) -> Tuple[List[np.ndarray], np.ndarray]:
    images: List[np.ndarray] = []
    labels: List[int] = []

    target_count = max(1, sample_count)
    for batch_x, batch_y in dataset:
        batch_x_np = batch_x.numpy()
        batch_y_np = np.argmax(batch_y.numpy(), axis=1)

        for i in range(batch_x_np.shape[0]):
            images.append(batch_x_np[i].astype(np.float32))
            labels.append(int(batch_y_np[i]))
            if len(images) >= target_count:
                return images, np.asarray(labels, dtype=np.int32)

    return images, np.asarray(labels, dtype=np.int32)


def evaluate_tflite_accuracy_on_dataset(model_path: Path, dataset: tf.data.Dataset) -> float:
    if not model_path.exists():
        return float("nan")

    try:
        interpreter = create_tflite_interpreter_with_fallback(model_path)
    except Exception as exc:
        print(f"[WARNING] Could not evaluate {model_path.name}: {exc}")
        return float("nan")

    input_detail = interpreter.get_input_details()[0]
    output_detail = interpreter.get_output_details()[0]

    correct = 0
    total = 0

    for batch_x, batch_y in dataset:
        batch_x_np = batch_x.numpy()
        batch_y_np = np.argmax(batch_y.numpy(), axis=1)

        for i in range(batch_x_np.shape[0]):
            x = np.expand_dims(batch_x_np[i], axis=0).astype(np.float32)
            x = _quantize_input_if_needed(x, input_detail)

            interpreter.set_tensor(input_detail["index"], x)
            interpreter.invoke()
            y = interpreter.get_tensor(output_detail["index"])
            y = _dequantize_output_if_needed(y, output_detail)

            pred = int(np.argmax(y[0]))
            if pred == int(batch_y_np[i]):
                correct += 1
            total += 1

    return correct / total if total > 0 else float("nan")


def evaluate_keras_accuracy_on_dataset(model: tf.keras.Model, dataset: tf.data.Dataset) -> float:
    correct = 0
    total = 0

    for batch_x, batch_y in dataset:
        probs = model(batch_x, training=False).numpy()
        preds = np.argmax(probs, axis=1)
        y_true = np.argmax(batch_y.numpy(), axis=1)

        correct += int(np.sum(preds == y_true))
        total += len(y_true)

    return correct / total if total > 0 else float("nan")


def measure_keras_inference(model: tf.keras.Model, images: Sequence[np.ndarray]) -> Tuple[np.ndarray, float]:
    preds = []
    times_ms: List[float] = []

    for image in images:
        x = np.expand_dims(image, axis=0).astype(np.float32)
        start = time.perf_counter()
        y = model(x, training=False).numpy()[0]
        elapsed_ms = (time.perf_counter() - start) * 1000.0
        preds.append(y)
        times_ms.append(elapsed_ms)

    return np.asarray(preds), float(np.mean(times_ms)) if times_ms else float("nan")


def print_model_size_comparison_table(rows: Sequence[Tuple[str, float, float, float]]) -> None:
    print("\nModel Variant          | Size (MB) | Avg Inference (ms) | Val Accuracy")
    print("-----------------------|-----------|-------------------|-------------")
    for name, size_mb, avg_ms, val_acc in rows:
        size_txt = f"{size_mb:.4f}" if np.isfinite(size_mb) else "NA"
        ms_txt = f"{avg_ms:.4f}" if np.isfinite(avg_ms) else "NA"
        acc_txt = f"{val_acc * 100.0:.2f}%" if np.isfinite(val_acc) else "NA"
        print(f"{name:<22} | {size_txt:>9} | {ms_txt:>17} | {acc_txt:>11}")


def run_part5_tflite(
    best_model: tf.keras.Model,
    train_split_df: pd.DataFrame,
    val_df: pd.DataFrame,
    val_ds: tf.data.Dataset,
    class_names: Sequence[str],
    keras_val_metrics: Dict[str, float],
) -> None:
    print_section("PART 5 — TFLITE CONVERSION (ANDROID/FLUTTER READY)")

    print("\n[5.1] Export SavedModel")
    if SAVED_MODEL_DIR.exists():
        shutil.rmtree(SAVED_MODEL_DIR)
    tf.saved_model.save(best_model, str(SAVED_MODEL_DIR))
    print(f"SavedModel exported to: {SAVED_MODEL_DIR}")

    size_map = convert_keras_to_tflite(best_model, train_split_df)

    print("\n[5.5] TFLite model verification")
    n_verify = min(10, len(val_df))
    verify_images, verify_labels = collect_preprocessed_samples(val_ds, n_verify)
    if len(verify_images) == 0:
        raise RuntimeError("No validation samples available for TFLite verification.")

    print(
        "  Using preprocessed tensors from val_ds for parity checks "
        "(removes PIL-vs-TF resize mismatch)."
    )

    keras_probs, keras_avg_ms = measure_keras_inference(best_model, verify_images)
    keras_preds = np.argmax(keras_probs, axis=1)
    verify_keras_acc = float(np.mean(keras_preds == verify_labels) * 100.0)
    print(f"  Keras sample accuracy ({len(verify_images)} imgs): {verify_keras_acc:.2f}%")

    agreement_stats: Dict[str, float] = {}
    avg_ms_stats: Dict[str, float] = {"keras": keras_avg_ms}

    tflite_models = {
        "tflite_float32": TFLITE_FLOAT32_PATH,
        "tflite_dynamic": TFLITE_DYNAMIC_PATH,
        "tflite_int8": TFLITE_INT8_PATH,
    }

    for key, model_path in tflite_models.items():
        if not model_path.exists():
            print(f"  {key}: model not found, skipping verification")
            agreement_stats[key] = float("nan")
            avg_ms_stats[key] = float("nan")
            continue

        try:
            probs, avg_ms = run_tflite_batch_inference(model_path, verify_images)
            preds = np.argmax(probs, axis=1)

            agreement = float(np.mean(preds == keras_preds) * 100.0)
            sample_acc = float(np.mean(preds == verify_labels) * 100.0)
            mean_abs_diff = float(np.mean(np.abs(probs - keras_probs)))
            agreement_stats[key] = agreement
            avg_ms_stats[key] = avg_ms

            print(
                f"  {model_path.name}: agreement with Keras = {agreement:.2f}% | "
                f"sample acc = {sample_acc:.2f}% | "
                f"mean|prob_diff| = {mean_abs_diff:.6f} | "
                f"avg inference = {avg_ms:.4f} ms/image"
            )
        except Exception as exc:
            agreement_stats[key] = float("nan")
            avg_ms_stats[key] = float("nan")
            print(f"  {model_path.name}: verification failed ({exc})")

    print("\n[5.6] Writing labels file")
    write_labels_file(class_names)

    keras_size_mb = get_path_size_mb(PHASE2_MODEL_PATH)
    keras_val_acc = evaluate_keras_accuracy_on_dataset(best_model, val_ds)
    keras_eval_acc = float(keras_val_metrics.get("accuracy", float("nan")))
    if np.isfinite(keras_eval_acc):
        print(
            f"Keras accuracy check: evaluate()={keras_eval_acc * 100.0:.2f}% | "
            f"argmax_acc={keras_val_acc * 100.0:.2f}%"
        )

    tflite_float_acc = evaluate_tflite_accuracy_on_dataset(TFLITE_FLOAT32_PATH, val_ds)
    tflite_dynamic_acc = evaluate_tflite_accuracy_on_dataset(TFLITE_DYNAMIC_PATH, val_ds)
    tflite_int8_acc = evaluate_tflite_accuracy_on_dataset(TFLITE_INT8_PATH, val_ds)

    print("\n[5.7] Model size/speed/accuracy comparison")
    table_rows = [
        ("Float32 Keras", keras_size_mb, avg_ms_stats.get("keras", float("nan")), keras_val_acc),
        (
            "TFLite Float32",
            size_map.get("tflite_float32", float("nan")),
            avg_ms_stats.get("tflite_float32", float("nan")),
            tflite_float_acc,
        ),
        (
            "TFLite Dynamic Quant",
            size_map.get("tflite_dynamic", float("nan")),
            avg_ms_stats.get("tflite_dynamic", float("nan")),
            tflite_dynamic_acc,
        ),
        (
            "TFLite INT8",
            size_map.get("tflite_int8", float("nan")),
            avg_ms_stats.get("tflite_int8", float("nan")),
            tflite_int8_acc,
        ),
    ]
    print_model_size_comparison_table(table_rows)


def generate_flutter_integration_markdown() -> None:
    print_section("PART 6 — FLUTTER INTEGRATION GUIDE")

    markdown_content = """# Flutter Integration Guide for Paddy Disease Classifier

## 6.1 `pubspec.yaml` dependencies

```yaml
dependencies:
  tflite_flutter: ^0.10.4
  image: ^4.1.3
  camera: ^0.10.5+9
```

## 6.2 Assets section

```yaml
flutter:
  assets:
    - assets/tflite/paddy_mobilenetv3_int8.tflite
    - assets/tflite/labels.txt
```

## 6.3 Full Dart inference code snippet

```dart
import 'dart:typed_data';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:tflite_flutter/tflite_flutter.dart';

class Prediction {
  final String label;
  final double confidence;
  Prediction(this.label, this.confidence);
}

class PaddyClassifier {
  static const int inputSize = 224;
  late Interpreter _interpreter;
  late List<String> _labels;

  Future<void> load() async {
    _interpreter = await Interpreter.fromAsset(
      'tflite/paddy_mobilenetv3_int8.tflite',
      options: InterpreterOptions()..threads = 4,
    );

    final labelsRaw = await rootBundle.loadString('assets/tflite/labels.txt');
    _labels = labelsRaw
        .split('\n')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
  }

  List<List<List<List<double>>>> _preprocess(Uint8List imageBytes) {
    final decoded = img.decodeImage(imageBytes)!;
    final resized = img.copyResize(
      decoded,
      width: inputSize,
      height: inputSize,
      interpolation: img.Interpolation.linear,
    );

    final input = List.generate(
      1,
      (_) => List.generate(
        inputSize,
        (y) => List.generate(
          inputSize,
          (x) {
            final pixel = resized.getPixel(x, y);
            final r = pixel.r.toDouble() / 255.0;
            final g = pixel.g.toDouble() / 255.0;
            final b = pixel.b.toDouble() / 255.0;
            return [r, g, b];
          },
        ),
      ),
    );

    return input;
  }

  Future<Map<String, dynamic>> predict(Uint8List imageBytes) async {
    final input = _preprocess(imageBytes);
    final output = List.generate(1, (_) => List<double>.filled(_labels.length, 0.0));

    _interpreter.run(input, output);
    final probs = output[0];

    final indexed = probs.asMap().entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    final top1 = indexed.first;
    final top3 = indexed.take(3).map((entry) {
      return Prediction(_labels[entry.key], entry.value);
    }).toList();

    return {
      'top1': Prediction(_labels[top1.key], top1.value),
      'top3': top3,
      'scores': probs,
    };
  }

  void close() {
    _interpreter.close();
  }
}

/*
Usage in UI:
1) Load model once (e.g., initState)
2) Capture image from camera package
3) Call classifier.predict(bytes)
4) Display top1 + top3 results:

final result = await classifier.predict(bytes);
final top1 = result['top1'] as Prediction;
final top3 = result['top3'] as List<Prediction>;

Text('Top-1: ${top1.label} (${(top1.confidence * 100).toStringAsFixed(1)}%)');
for (final p in top3) {
  Text('${p.label}: ${(p.confidence * 100).toStringAsFixed(1)}%');
}
*/
```

## 6.4 Android `build.gradle` settings

```gradle
android {
    aaptOptions {
        noCompress "tflite"
    }
}
```

## 6.5 Permissions in `AndroidManifest.xml`

```xml
<uses-permission android:name="android.permission.CAMERA"/>
```

## 6.6 Recommended model for production

Use `paddy_mobilenetv3_int8.tflite` for production Flutter apps.

- Smallest model size, easiest to ship and update.
- Fastest on-device inference on most Android phones.
- Usually very close to float32 accuracy; verify on your validation/test set.

Tradeoff summary:
- Float32: best numerical fidelity, largest size, slower inference.
- Dynamic quant: medium size/speed, often minimal accuracy drop.
- INT8: smallest and fastest, potential slight accuracy reduction.
"""

    with open(FLUTTER_MD_PATH, "w", encoding="utf-8") as f:
        f.write(markdown_content)

    print(f"Flutter guide written to: {FLUTTER_MD_PATH}")


def write_requirements_txt() -> None:
    requirements = """tensorflow[and-cuda]>=2.12
numpy
pandas
scikit-learn
matplotlib
seaborn
Pillow
"""
    with open(REQUIREMENTS_PATH, "w", encoding="utf-8") as f:
        f.write(requirements)
    print(f"requirements.txt written to: {REQUIREMENTS_PATH}")


def run_part7_final_checks() -> None:
    print_section("PART 7 — OUTPUT STRUCTURE & FINAL CHECKS")

    expected_paths = [
        OUTPUT_DIR / "paddy_mobilenetv3.py",
        PLOTS_DIR / "01_class_distribution.png",
        PLOTS_DIR / "02_sample_grid.png",
        PLOTS_DIR / "03_image_stats.png",
        PLOTS_DIR / "04_pixel_intensity.png",
        PLOTS_DIR / "05_variety_age_analysis.png",
        PLOTS_DIR / "06_variety_label_heatmap.png",
        PLOTS_DIR / "07_phase1_training_curves.png",
        PLOTS_DIR / "08_phase2_training_curves.png",
        PLOTS_DIR / "09_confusion_matrix.png",
        PLOTS_DIR / "10_per_class_accuracy.png",
        PLOTS_DIR / "11_misclassified_samples.png",
        PLOTS_DIR / "12_gradcam.png",
        MODELS_DIR / "best_phase1.keras",
        MODELS_DIR / "best_phase2.keras",
        SAVED_MODEL_DIR,
        TFLITE_FLOAT32_PATH,
        TFLITE_DYNAMIC_PATH,
        TFLITE_INT8_PATH,
        LABELS_TXT_PATH,
        LABEL_MAP_JSON_PATH,
        PHASE1_LOG_PATH,
        PHASE2_LOG_PATH,
        FLUTTER_MD_PATH,
        REQUIREMENTS_PATH,
    ]

    for p in expected_paths:
        state = "OK" if p.exists() else "MISSING"
        print(f"[{state:7}] {p}")


def main() -> None:
    ensure_output_structure()
    configure_gpu()

    if os.environ.get("PADDY_ONLY_GPU_CHECK") == "1":
        print("PADDY_ONLY_GPU_CHECK=1 set; exiting after GPU verification.")
        return

    train_df = load_train_dataframe()
    class_names = sorted(train_df["label"].unique().tolist())
    print(f"\nDetected {len(class_names)} classes: {class_names}")

    _ = run_part1_eda(train_df, class_names)

    (
        train_split_df,
        val_split_df,
        train_ds,
        val_ds,
        class_weight_dict,
        _,
    ) = run_part2_preprocessing(train_df, class_names)

    if SKIP_TRAINING_IF_BEST_MODEL_EXISTS and PHASE2_MODEL_PATH.exists():
        print_section("PART 3 — MODEL: MobileNetV3 (TFLite-Optimized)")
        print(f"Skipping training because existing model found: {PHASE2_MODEL_PATH}")
        if not PHASE1_MODEL_PATH.exists():
            print("Note: best_phase1.keras is missing; continuing with best_phase2.keras only.")
    else:
        run_part3_training(
            train_ds=train_ds,
            val_ds=val_ds,
            class_weight_dict=class_weight_dict,
            num_classes=len(class_names),
        )

    best_model, metrics, _, _, _ = run_part4_evaluation(
        val_ds=val_ds,
        val_df=val_split_df,
        class_names=class_names,
    )

    run_part5_tflite(
        best_model=best_model,
        train_split_df=train_split_df,
        val_df=val_split_df,
        val_ds=val_ds,
        class_names=class_names,
        keras_val_metrics=metrics,
    )

    generate_flutter_integration_markdown()
    write_requirements_txt()
    run_part7_final_checks()


if __name__ == "__main__":
    main()
