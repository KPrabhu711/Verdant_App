# Rice Leaf Disease Pipeline Summary

## 1) What was changed in the pipeline

- Updated the pipeline to support datasets without `train.csv`.
- Added folder-based loading from class directories under either:
  - `DATA_DIR/train_images/<class_name>/*` or
  - `DATA_DIR/train/<class_name>/*`
- Added fallback handling for missing metadata (`variety`, `age`) so EDA still runs and saves all required plots.
- Enforced GPU usage in the script (`REQUIRE_GPU=True`) and added CUDA library path auto-setup for TensorFlow in the venv.
- Cleared previous artifacts before retraining (`plots/`, `models/`, `logs/`, `saved_model/`, `tflite/`).

## 2) Dataset used

- Root: `/home/hunt/MyProjects/Paddy_doc_model/dataset/Rice_Leaf_Diease`
- Train folder: `/home/hunt/MyProjects/Paddy_doc_model/dataset/Rice_Leaf_Diease/train`
- Total images discovered: **15,023**
- Number of classes: **10**

Class counts:

| Class | Count |
|---|---:|
| bacterial_leaf_blight | 1,386 |
| brown_spot | 1,480 |
| healthy | 1,491 |
| leaf_blast | 1,801 |
| leaf_scald | 1,670 |
| narrow_brown_spot | 1,416 |
| neck_blast | 1,000 |
| rice_hispa | 1,461 |
| sheath_blight | 1,578 |
| tungro | 1,740 |

## 3) Preprocessing and split

- Reproducibility seed: `42`
- Input size: `224x224x3`
- Split: `80/20` stratified
  - Train: **12,018**
  - Validation: **3,005**
- Training augmentations (TFLite-safe Keras layers):
  - `RandomFlip(horizontal_and_vertical)`
  - `RandomRotation(0.15)`
  - `RandomZoom(0.1)`
  - `RandomContrast(0.1)`
  - `RandomBrightness(0.1)`
  - Rescaling to `[0,1]`
- `tf.data` pipeline with cache/shuffle/batch/prefetch.
- Class weights computed and applied during both training phases.

## 4) Model and training setup

- Backbone: `MobileNetV3Large` (`include_top=False`, `weights='imagenet'`, `include_preprocessing=False`)
- Head:
  - `GlobalAveragePooling2D`
  - `BatchNormalization`
  - `Dense(256, hard_swish)` + `Dropout(0.3)`
  - `Dense(128, hard_swish)` + `Dropout(0.2)`
  - `Dense(10, softmax)`

Training schedule:

1. **Phase 1 (feature extraction)**
   - Base frozen
   - Adam `1e-3`
   - Label smoothing `0.1`
   - Max 20 epochs, checkpoint + early stop + LR reduce

2. **Phase 2 (fine-tuning)**
   - Last 40 backbone layers unfrozen
   - BatchNorm layers kept frozen
   - Adam `1e-5`
   - Max 30 epochs, checkpoint + early stop + LR reduce

## 5) Training/evaluation results

### Best epochs from logs

| Phase | Best Epoch | Val Accuracy | Val Loss | Val Top-3 |
|---|---:|---:|---:|---:|
| Phase 1 | 17 | 0.9368 | 0.6816 | 0.9940 |
| Phase 2 | 14 | 0.9511 | 0.6547 | 0.9957 |

### Final best model evaluation (best phase-2 checkpoint)

- Validation loss: **0.6548**
- Validation accuracy: **0.9511**
- Validation top-3 accuracy: **0.9957**

## 6) TFLite conversion and verification

Generated files:

- `/home/hunt/MyProjects/Paddy_doc_model/paddy_mobilenetv3_pipeline/tflite/paddy_mobilenetv3_float32.tflite`
- `/home/hunt/MyProjects/Paddy_doc_model/paddy_mobilenetv3_pipeline/tflite/paddy_mobilenetv3_dynamic_quant.tflite`
- `/home/hunt/MyProjects/Paddy_doc_model/paddy_mobilenetv3_pipeline/tflite/paddy_mobilenetv3_int8.tflite`

### Size + performance summary

| Model | Size (MB) | Full Val Accuracy | 10-sample Agreement vs Keras | Avg ms/img (10 samples) |
|---|---:|---:|---:|---:|
| Keras (`best_phase2.keras`) | 31.1702 | 0.9511 | - | 125.9962 |
| TFLite Float32 | 12.4395 | 0.9511 | 1.0000 | 6.3581 |
| TFLite Dynamic Quant | 3.4280 | 0.9431 | 1.0000 | 12.4158 |
| TFLite INT8 | 3.6324 | 0.5691 | 0.6000 | 135.4552 |

Notes:

- Float32 TFLite is numerically very close to Keras (`mean abs prob diff ~4.26e-07`).
- INT8 model required interpreter fallback runtime (XNNPACK could not prepare on this desktop setup) and showed large accuracy drop in this run.

## 7) Labels and class index mapping

- Index-ordered labels file:
  - `/home/hunt/MyProjects/Paddy_doc_model/paddy_mobilenetv3_pipeline/tflite/labels.txt`
- Explicit class->index map:
  - `/home/hunt/MyProjects/Paddy_doc_model/paddy_mobilenetv3_pipeline/tflite/label_map_class_to_index.json`

Current mapping:

| Class | Index |
|---|---:|
| bacterial_leaf_blight | 0 |
| brown_spot | 1 |
| healthy | 2 |
| leaf_blast | 3 |
| leaf_scald | 4 |
| narrow_brown_spot | 5 |
| neck_blast | 6 |
| rice_hispa | 7 |
| sheath_blight | 8 |
| tungro | 9 |

## 8) Main artifacts produced

- Script: `/home/hunt/MyProjects/Paddy_doc_model/paddy_mobilenetv3_pipeline/paddy_mobilenetv3.py`
- Best models:
  - `/home/hunt/MyProjects/Paddy_doc_model/paddy_mobilenetv3_pipeline/models/best_phase1.keras`
  - `/home/hunt/MyProjects/Paddy_doc_model/paddy_mobilenetv3_pipeline/models/best_phase2.keras`
- Logs:
  - `/home/hunt/MyProjects/Paddy_doc_model/paddy_mobilenetv3_pipeline/logs/phase1_training.csv`
  - `/home/hunt/MyProjects/Paddy_doc_model/paddy_mobilenetv3_pipeline/logs/phase2_training.csv`
- Plots:
  - `/home/hunt/MyProjects/Paddy_doc_model/paddy_mobilenetv3_pipeline/plots/01_class_distribution.png`
  - `/home/hunt/MyProjects/Paddy_doc_model/paddy_mobilenetv3_pipeline/plots/02_sample_grid.png`
  - `/home/hunt/MyProjects/Paddy_doc_model/paddy_mobilenetv3_pipeline/plots/03_image_stats.png`
  - `/home/hunt/MyProjects/Paddy_doc_model/paddy_mobilenetv3_pipeline/plots/04_pixel_intensity.png`
  - `/home/hunt/MyProjects/Paddy_doc_model/paddy_mobilenetv3_pipeline/plots/05_variety_age_analysis.png`
  - `/home/hunt/MyProjects/Paddy_doc_model/paddy_mobilenetv3_pipeline/plots/06_variety_label_heatmap.png`
  - `/home/hunt/MyProjects/Paddy_doc_model/paddy_mobilenetv3_pipeline/plots/07_phase1_training_curves.png`
  - `/home/hunt/MyProjects/Paddy_doc_model/paddy_mobilenetv3_pipeline/plots/08_phase2_training_curves.png`
  - `/home/hunt/MyProjects/Paddy_doc_model/paddy_mobilenetv3_pipeline/plots/09_confusion_matrix.png`
  - `/home/hunt/MyProjects/Paddy_doc_model/paddy_mobilenetv3_pipeline/plots/10_per_class_accuracy.png`
  - `/home/hunt/MyProjects/Paddy_doc_model/paddy_mobilenetv3_pipeline/plots/11_misclassified_samples.png`
  - `/home/hunt/MyProjects/Paddy_doc_model/paddy_mobilenetv3_pipeline/plots/12_gradcam.png`
