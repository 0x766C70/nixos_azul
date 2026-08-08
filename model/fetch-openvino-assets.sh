#!/usr/bin/env bash
set -euo pipefail

MODEL_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"

curl -fsSL \
  "https://storage.openvinotoolkit.org/repositories/open_model_zoo/public/2022.1/ssdlite_mobilenet_v2/FP16/ssdlite_mobilenet_v2.xml" \
  -o "${MODEL_DIR}/ssdlite_mobilenet_v2.xml"

curl -fsSL \
  "https://raw.githubusercontent.com/openvinotoolkit/open_model_zoo/master/data/dataset_classes/coco_91cl_bkgr.txt" \
  -o "${MODEL_DIR}/coco_91cl_bkgr.txt"
