# Verdant

Verdant is a rice-leaf disease detection project with two main parts:

- A Flutter app (`verdant/`) for on-device diagnosis with TFLite.
- A Python training pipeline (`model_training/paddy_mobilenetv3_pipeline/`) for MobileNetV3 model training, evaluation, and export.

## Demo Video

YouTube demo link: `https://youtube.com/shorts/PbqC-EEFT50?feature=share`

## Repository Structure

- `verdant/` - Flutter application (mobile inference + web mock demo flow)
- `model_training/paddy_mobilenetv3_pipeline/` - End-to-end model pipeline and generated artifacts

## Flutter App (`verdant/`)

### What it does

1. Capture or select a rice leaf image.
2. Run image quality checks (size, blur, brightness, glare).
3. Localize and crop leaf region.
4. Run TFLite classification (with optional full-image vs crop decision logic).
5. Show prediction + confidence.
6. Fetch detailed guidance from Groq (if API key is configured).
7. Show offline buy/recommendation options from catalog data.

### Runtime modes

- Mobile: real TFLite inference using `assets/models/classifier_mnv3.tflite`
- Web: mock/demo flow (for browser UI testing)

### Supported classes

The app currently ships with 10 rice classes from `verdant/assets/data/label_map.json`:

- `bacterial_leaf_blight`
- `brown_spot`
- `healthy`
- `leaf_blast`
- `leaf_scald`
- `narrow_brown_spot`
- `neck_blast`
- `rice_hispa`
- `sheath_blight`
- `tungro`

### Run the app

```bash
cd verdant
flutter pub get
flutter run
```

Optional Groq setup (for detailed AI guidance):

- Add `GROQ_API_KEY=your_key_here` to `verdant/.env`

Run web demo mode:

```bash
cd verdant
flutter run -d chrome
```

## Model Training Pipeline (`model_training/paddy_mobilenetv3_pipeline/`)

Main script: `model_training/paddy_mobilenetv3_pipeline/paddy_mobilenetv3.py`

What it includes:

- EDA and dataset analysis plots
- Stratified split + augmentation + class weighting
- MobileNetV3Large training (feature extraction + fine-tuning)
- Evaluation (classification report, confusion matrix, per-class accuracy, misclassifications, Grad-CAM)
- TFLite conversion (float32, dynamic quant, int8)
- Label export and Flutter integration guide generation

### Install training dependencies

```bash
pip install -r model_training/paddy_mobilenetv3_pipeline/requirements.txt
```

### Run training pipeline

```bash
python model_training/paddy_mobilenetv3_pipeline/paddy_mobilenetv3.py
```

GPU check only:

```bash
PADDY_ONLY_GPU_CHECK=1 python model_training/paddy_mobilenetv3_pipeline/paddy_mobilenetv3.py
```

### Expected dataset layout

The script expects dataset files under:

- `model_training/dataset/Rice_Leaf_Diease/train/<class_name>/*`
  or
- `model_training/dataset/Rice_Leaf_Diease/train_images/<class_name>/*`

`train.csv` is optional; the script can build metadata directly from folders.

### Generated artifacts

Outputs are written inside `model_training/paddy_mobilenetv3_pipeline/`:

- `models/` - best phase checkpoints (`best_phase1.keras`, `best_phase2.keras`)
- `logs/` - training logs (`phase1_training.csv`, `phase2_training.csv`)
- `plots/` - EDA, training curves, confusion matrix, Grad-CAM, etc.
- `saved_model/` - TensorFlow SavedModel export
- `tflite/` - TFLite models + labels/label map

## Notes

- For app-focused technical details, see `verdant/VERDANT_APP_SUMMARY.md`.
- For a full training run report, see `model_training/paddy_mobilenetv3_pipeline/RUN_SUMMARY.md`.
