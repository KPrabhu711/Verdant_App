#!/usr/bin/env python3
"""Compare Verdant crop-vs-full-frame inference on one image."""

from __future__ import annotations

import argparse
import colorsys
import json
import math
import re
import sys
from collections import deque
from dataclasses import dataclass
from pathlib import Path
from typing import Any

MAX_IMAGE_SIZE_BYTES = 10 * 1024 * 1024
MAX_IMAGE_LONG_SIDE = 2048
INPUT_SIZE = 224
FULL_IMAGE_OVERRIDE_MARGIN = 0.08

DEFAULT_MODEL_PATH = Path("assets/models/classifier_mnv3.tflite")
DEFAULT_LABELS_PATH = Path("assets/data/label_map.json")

RICE_DISPLAY_NAME_OVERRIDES = {
    "bacterial_leaf_blight": "Rice Bacterial Leaf Blight",
    "brown_spot": "Rice Brown Spot",
    "healthy": "Healthy Rice Leaf",
    "leaf_blast": "Rice Leaf Blast",
    "leaf_scald": "Rice Leaf Scald",
    "narrow_brown_spot": "Rice Narrow Brown Spot",
    "neck_blast": "Rice Neck Blast",
    "rice_hispa": "Rice Hispa",
    "sheath_blight": "Rice Sheath Blight",
    "tungro": "Rice Tungro",
}


@dataclass(frozen=True)
class BoundingBox:
    left: int
    top: int
    right: int
    bottom: int
    pixels: int

    @property
    def width(self) -> int:
        return self.right - self.left + 1

    @property
    def height(self) -> int:
        return self.bottom - self.top + 1


@dataclass(frozen=True)
class CropInfo:
    resized_width: int
    resized_height: int
    box: BoundingBox
    used_center_fallback: bool


@dataclass(frozen=True)
class Prediction:
    label: str
    display_name: str
    confidence: float


@dataclass(frozen=True)
class InferenceResult:
    top_label: str
    display_name: str
    top_confidence: float
    top3: list[Prediction]


def parse_args(argv: list[str]) -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description=(
            "Run the same image through two paths:\n"
            "  1) Verdant localized crop + preprocessing + model\n"
            "  2) Direct full image + preprocessing + model"
        )
    )
    parser.add_argument("--image", required=True, help="Path to test image")
    parser.add_argument(
        "--model",
        default=str(DEFAULT_MODEL_PATH),
        help=f"TFLite model path (default: {DEFAULT_MODEL_PATH})",
    )
    parser.add_argument(
        "--labels",
        default=str(DEFAULT_LABELS_PATH),
        help=f"Label map JSON path (default: {DEFAULT_LABELS_PATH})",
    )
    parser.add_argument(
        "--save-crop",
        default=None,
        help="Optional output path to write localized crop PNG",
    )
    return parser.parse_args(argv)


def main(argv: list[str]) -> int:
    args = parse_args(argv)

    image_path = Path(args.image)
    model_path = Path(args.model)
    labels_path = Path(args.labels)

    if not image_path.exists():
        print(f"Image not found: {image_path}", file=sys.stderr)
        return 2
    if not model_path.exists():
        print(f"Model file not found: {model_path}", file=sys.stderr)
        return 2
    if not labels_path.exists():
        print(f"Label map not found: {labels_path}", file=sys.stderr)
        return 2

    try:
        from PIL import Image
    except ImportError:
        print(
            "Missing dependency: Pillow. Install with `python3 -m pip install Pillow`.",
            file=sys.stderr,
        )
        return 2

    try:
        import numpy as np
    except ImportError:
        print(
            "Missing dependency: numpy. Install with `python3 -m pip install numpy`.",
            file=sys.stderr,
        )
        return 2

    interpreter_cls, runtime_name = _load_interpreter_class()
    if interpreter_cls is None:
        print(
            "Missing TFLite runtime. Install one of:\n"
            "  python3 -m pip install tflite-runtime\n"
            "  python3 -m pip install tensorflow",
            file=sys.stderr,
        )
        return 2

    try:
        with Image.open(image_path) as opened:
            source_rgb = opened.convert("RGB")
    except Exception as error:  # noqa: BLE001
        print(f"Failed to read image: {error}", file=sys.stderr)
        return 1

    original_size_bytes = image_path.stat().st_size
    preprocessed_source = resize_large_image_if_needed(
        source_rgb,
        original_size_bytes=original_size_bytes,
        image_module=Image,
    )

    localized_crop, crop_info = extract_leaf_crop(preprocessed_source, Image)

    if args.save_crop:
        crop_path = Path(args.save_crop)
        crop_path.parent.mkdir(parents=True, exist_ok=True)
        localized_crop.save(crop_path, format="PNG")

    try:
        index_to_label = parse_index_label_map(json.loads(labels_path.read_text()))
    except Exception as error:  # noqa: BLE001
        print(f"Failed to parse labels: {error}", file=sys.stderr)
        return 1

    try:
        interpreter = interpreter_cls(model_path=str(model_path))
        interpreter.allocate_tensors()
    except Exception as error:  # noqa: BLE001
        print(f"Failed to initialize interpreter: {error}", file=sys.stderr)
        return 1

    try:
        crop_result = run_inference(
            interpreter=interpreter,
            image_obj=localized_crop,
            index_to_label=index_to_label,
            np_module=np,
            image_module=Image,
        )
        full_result = run_inference(
            interpreter=interpreter,
            image_obj=preprocessed_source,
            index_to_label=index_to_label,
            np_module=np,
            image_module=Image,
        )
    except Exception as error:  # noqa: BLE001
        print(f"Inference failed: {error}", file=sys.stderr)
        return 1

    selected_path = select_path(crop_result, full_result)
    selected_result = crop_result if selected_path == "localized_crop" else full_result

    print(f"Runtime: {runtime_name}")
    print(f"Image: {image_path}")
    print(f"Original image size: {original_size_bytes} bytes")
    print(
        "Image used for inference: "
        f"{preprocessed_source.width}x{preprocessed_source.height}"
    )
    print(
        "Localization working size: "
        f"{crop_info.resized_width}x{crop_info.resized_height}"
    )
    print(
        "Localization box: "
        f"left={crop_info.box.left}, top={crop_info.box.top}, "
        f"w={crop_info.box.width}, h={crop_info.box.height}, "
        f"center_fallback={crop_info.used_center_fallback}"
    )
    print(
        "Localized crop final size: "
        f"{localized_crop.width}x{localized_crop.height}"
    )
    if args.save_crop:
        print(f"Localized crop saved to: {args.save_crop}")

    print()
    print_result_block("Path A - Localized Crop + Model", crop_result)
    print()
    print_result_block("Path B - Direct Full Image + Model", full_result)
    print()
    print(
        "Selection rule: choose full-frame only if it beats crop by "
        f"{FULL_IMAGE_OVERRIDE_MARGIN * 100:.1f}% confidence."
    )
    print(
        f"Selected: {selected_path} -> {selected_result.display_name} "
        f"({selected_result.top_confidence * 100:.2f}%)"
    )

    return 0


def _load_interpreter_class() -> tuple[Any | None, str | None]:
    try:
        from tflite_runtime.interpreter import Interpreter

        return Interpreter, "tflite-runtime"
    except ImportError:
        pass

    try:
        from tensorflow.lite.python.interpreter import Interpreter

        return Interpreter, "tensorflow"
    except Exception:  # noqa: BLE001
        pass

    try:
        from tensorflow.lite import Interpreter

        return Interpreter, "tensorflow"
    except Exception:  # noqa: BLE001
        return None, None


def resize_large_image_if_needed(image_obj: Any, original_size_bytes: int, image_module: Any) -> Any:
    if original_size_bytes <= MAX_IMAGE_SIZE_BYTES:
        return image_obj

    longest = max(image_obj.width, image_obj.height)
    if longest <= MAX_IMAGE_LONG_SIDE:
        return image_obj

    scale = MAX_IMAGE_LONG_SIDE / float(longest)
    new_width = max(1, dart_round(image_obj.width * scale))
    new_height = max(1, dart_round(image_obj.height * scale))
    return image_obj.resize((new_width, new_height), resample=_bilinear(image_module))


def extract_leaf_crop(source_image: Any, image_module: Any) -> tuple[Any, CropInfo]:
    resized = resize_longest_side(source_image, longest_side=512, image_module=image_module)
    width = resized.width
    height = resized.height

    mask = build_green_mask(resized)
    cleaned = erode(mask, width, height, kernel_size=3)
    cleaned = dilate(cleaned, width, height, kernel_size=5)
    cleaned = dilate(cleaned, width, height, kernel_size=5)

    largest = find_largest_component(cleaned, width, height)
    used_center_fallback = False
    if largest is None or (largest.pixels / float(width * height)) < 0.05:
        box = center_crop_box(width, height, fraction=0.60)
        used_center_fallback = True
    else:
        box = largest

    box = pad_bounding_box(box, width, height, padding_fraction=0.10)
    crop = resized.crop((box.left, box.top, box.right + 1, box.bottom + 1))
    crop_224 = crop.resize((INPUT_SIZE, INPUT_SIZE), resample=_bilinear(image_module))

    info = CropInfo(
        resized_width=width,
        resized_height=height,
        box=box,
        used_center_fallback=used_center_fallback,
    )
    return crop_224, info


def resize_longest_side(image_obj: Any, longest_side: int, image_module: Any) -> Any:
    current_longest = max(image_obj.width, image_obj.height)
    if current_longest <= longest_side:
        return image_obj

    scale = longest_side / float(current_longest)
    new_width = max(1, dart_round(image_obj.width * scale))
    new_height = max(1, dart_round(image_obj.height * scale))
    return image_obj.resize((new_width, new_height), resample=_bilinear(image_module))


def build_green_mask(image_obj: Any) -> list[int]:
    rgb = image_obj.convert("RGB")
    pixels = rgb.load()
    width = rgb.width
    height = rgb.height
    mask: list[int] = [0] * (width * height)

    index = 0
    for y in range(height):
        for x in range(width):
            r, g, b = pixels[x, y]
            hue, sat, val = rgb_to_hsv_degrees(r, g, b)
            is_green = (
                35.0 <= hue <= 165.0
                and sat > 0.20
                and val >= 0.10
                and val <= 0.92
            )
            mask[index] = 1 if is_green else 0
            index += 1

    return mask


def erode(mask: list[int], width: int, height: int, kernel_size: int) -> list[int]:
    output = [0] * len(mask)
    radius = kernel_size // 2

    for y in range(height):
        for x in range(width):
            keep = 1
            for ky in range(-radius, radius + 1):
                if keep == 0:
                    break
                for kx in range(-radius, radius + 1):
                    nx = x + kx
                    ny = y + ky
                    if nx < 0 or ny < 0 or nx >= width or ny >= height:
                        keep = 0
                        break
                    if mask[ny * width + nx] == 0:
                        keep = 0
                        break
            output[y * width + x] = keep

    return output


def dilate(mask: list[int], width: int, height: int, kernel_size: int) -> list[int]:
    output = [0] * len(mask)
    radius = kernel_size // 2

    for y in range(height):
        for x in range(width):
            value = 0
            for ky in range(-radius, radius + 1):
                if value == 1:
                    break
                for kx in range(-radius, radius + 1):
                    nx = x + kx
                    ny = y + ky
                    if nx < 0 or ny < 0 or nx >= width or ny >= height:
                        continue
                    if mask[ny * width + nx] == 1:
                        value = 1
                        break
            output[y * width + x] = value

    return output


def find_largest_component(mask: list[int], width: int, height: int) -> BoundingBox | None:
    visited = [0] * len(mask)
    best: BoundingBox | None = None

    for y in range(height):
        for x in range(width):
            index = y * width + x
            if mask[index] == 0 or visited[index] == 1:
                continue
            component = flood_fill(mask, visited, width, height, x, y)
            if best is None or component.pixels > best.pixels:
                best = component

    return best


def flood_fill(
    mask: list[int],
    visited: list[int],
    width: int,
    height: int,
    start_x: int,
    start_y: int,
) -> BoundingBox:
    queue: deque[int] = deque()
    start_index = start_y * width + start_x
    queue.append(start_index)
    visited[start_index] = 1

    min_x = start_x
    max_x = start_x
    min_y = start_y
    max_y = start_y
    pixels = 0

    while queue:
        current = queue.popleft()
        x = current % width
        y = current // width
        pixels += 1

        min_x = min(min_x, x)
        max_x = max(max_x, x)
        min_y = min(min_y, y)
        max_y = max(max_y, y)

        for dy in range(-1, 2):
            for dx in range(-1, 2):
                if dx == 0 and dy == 0:
                    continue
                nx = x + dx
                ny = y + dy
                if nx < 0 or ny < 0 or nx >= width or ny >= height:
                    continue
                neighbor_index = ny * width + nx
                if visited[neighbor_index] == 1 or mask[neighbor_index] == 0:
                    continue
                visited[neighbor_index] = 1
                queue.append(neighbor_index)

    return BoundingBox(
        left=min_x,
        top=min_y,
        right=max_x,
        bottom=max_y,
        pixels=pixels,
    )


def center_crop_box(width: int, height: int, fraction: float) -> BoundingBox:
    crop_width = max(1, dart_round(width * fraction))
    crop_height = max(1, dart_round(height * fraction))
    left = dart_round((width - crop_width) / 2.0)
    top = dart_round((height - crop_height) / 2.0)
    return BoundingBox(
        left=left,
        top=top,
        right=left + crop_width - 1,
        bottom=top + crop_height - 1,
        pixels=crop_width * crop_height,
    )


def pad_bounding_box(
    box: BoundingBox,
    max_width: int,
    max_height: int,
    padding_fraction: float,
) -> BoundingBox:
    pad_x = dart_round(box.width * padding_fraction)
    pad_y = dart_round(box.height * padding_fraction)

    left = max(0, box.left - pad_x)
    top = max(0, box.top - pad_y)
    right = min(max_width - 1, box.right + pad_x)
    bottom = min(max_height - 1, box.bottom + pad_y)

    return BoundingBox(
        left=left,
        top=top,
        right=right,
        bottom=bottom,
        pixels=box.pixels,
    )


def run_inference(
    interpreter: Any,
    image_obj: Any,
    index_to_label: dict[int, str],
    np_module: Any,
    image_module: Any,
) -> InferenceResult:
    input_details = interpreter.get_input_details()[0]
    output_details = interpreter.get_output_details()[0]

    resized = image_obj.convert("RGB").resize(
        (INPUT_SIZE, INPUT_SIZE),
        resample=_box(image_module),
    )
    input_tensor = np_module.asarray(resized, dtype=np_module.float32)
    input_tensor = input_tensor / 255.0
    input_tensor = np_module.expand_dims(input_tensor, axis=0)

    if input_details["dtype"] != np_module.float32:
        scale, zero_point = input_details.get("quantization", (0.0, 0))
        if scale and scale > 0:
            input_tensor = (input_tensor / scale + zero_point).astype(input_details["dtype"])
        else:
            input_tensor = input_tensor.astype(input_details["dtype"])

    interpreter.set_tensor(input_details["index"], input_tensor)
    interpreter.invoke()

    raw_output = interpreter.get_tensor(output_details["index"]).reshape(-1).tolist()
    probabilities = ensure_probabilities(raw_output)

    scored = list(enumerate(probabilities))
    scored.sort(key=lambda item: item[1], reverse=True)

    top3: list[Prediction] = []
    for class_index, confidence in scored[:3]:
        raw_label = index_to_label.get(class_index, f"unknown_{class_index}")
        normalized = normalize_label(raw_label)
        top3.append(
            Prediction(
                label=normalized,
                display_name=to_display_name(normalized),
                confidence=float(confidence),
            )
        )

    if scored:
        top_index, top_conf = scored[0]
    else:
        top_index, top_conf = 0, 0.0

    top_label = normalize_label(index_to_label.get(top_index, "unknown"))
    return InferenceResult(
        top_label=top_label,
        display_name=to_display_name(top_label),
        top_confidence=float(top_conf),
        top3=top3,
    )


def ensure_probabilities(raw: list[float]) -> list[float]:
    if not raw:
        return []

    min_value = raw[0]
    max_value = raw[0]
    total = 0.0
    for value in raw:
        min_value = min(min_value, value)
        max_value = max(max_value, value)
        total += value

    looks_like_probabilities = (
        min_value >= 0.0 and max_value <= 1.0 and abs(total - 1.0) <= 1e-3
    )
    if looks_like_probabilities:
        return raw

    exp_values: list[float] = []
    exp_sum = 0.0
    for value in raw:
        exp_value = math.exp(value - max_value)
        exp_values.append(exp_value)
        exp_sum += exp_value

    if exp_sum <= 0.0 or math.isnan(exp_sum) or math.isinf(exp_sum):
        return [0.0 for _ in raw]

    return [value / exp_sum for value in exp_values]


def parse_index_label_map(data: dict[str, Any]) -> dict[int, str]:
    if not isinstance(data, dict):
        raise ValueError("label_map JSON must be an object")

    values_are_int = all(isinstance(value, int) for value in data.values())
    if values_are_int:
        output: dict[int, str] = {}
        for label, index in data.items():
            output[int(index)] = normalize_label(label)
        return output

    output = {}
    for key, value in data.items():
        try:
            index = int(key)
        except ValueError:
            continue
        output[index] = normalize_label(str(value))
    return output


def normalize_label(raw: str) -> str:
    lower = raw.lower()
    with_underscores = re.sub(r"[^a-z0-9]+", "_", lower)
    compact = re.sub(r"_+", "_", with_underscores)
    return re.sub(r"^_|_$", "", compact)


def to_display_name(label: str) -> str:
    override = RICE_DISPLAY_NAME_OVERRIDES.get(label)
    if override is not None:
        return override

    words = [word for word in label.split("_") if word]
    return " ".join(word[:1].upper() + word[1:] for word in words)


def select_path(crop_result: InferenceResult, full_result: InferenceResult) -> str:
    if full_result.top_confidence >= crop_result.top_confidence + FULL_IMAGE_OVERRIDE_MARGIN:
        return "full_frame"
    return "localized_crop"


def print_result_block(title: str, result: InferenceResult) -> None:
    print(title)
    print(
        f"Top-1: {result.display_name} ({result.top_label}) "
        f"- {result.top_confidence * 100:.2f}%"
    )
    print("Top-3:")
    for rank, prediction in enumerate(result.top3, start=1):
        print(
            f"  {rank}. {prediction.display_name} ({prediction.label}) "
            f"- {prediction.confidence * 100:.2f}%"
        )


def rgb_to_hsv_degrees(r: int, g: int, b: int) -> tuple[float, float, float]:
    h, s, v = colorsys.rgb_to_hsv(r / 255.0, g / 255.0, b / 255.0)
    return h * 360.0, s, v


def dart_round(value: float) -> int:
    if value >= 0:
        return int(math.floor(value + 0.5))
    return int(math.ceil(value - 0.5))


def _bilinear(image_module: Any) -> Any:
    if hasattr(image_module, "Resampling"):
        return image_module.Resampling.BILINEAR
    return image_module.BILINEAR


def _box(image_module: Any) -> Any:
    if hasattr(image_module, "Resampling"):
        return image_module.Resampling.BOX
    return image_module.BOX


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
