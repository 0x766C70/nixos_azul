{ config
, pkgs
, ...
}:
let
  cameraUser = "azul_tapo";
  # TODO: migrate to agenix secret before going to production
  cameraPassword = "hmiME4jpNTcU14BSS4BD";
  cameraIp = "192.168.2.22";

  openvinoModelDir = "/var/lib/frigate/openvino-model";

  # Python script that converts the TensorFlow SSDLite model to OpenVINO IR format.
  # Mirrors what Frigate's Dockerfile does via build_ov_model.py.
  convertScript = pkgs.writeText "convert-openvino-model.py" ''
    import os
    import sys
    import openvino as ov
    import openvino.tools.mo.front as ov_mo_front
    from openvino.tools import mo

    models_dir = sys.argv[1]   # path to extracted TF model directory
    output_dir = sys.argv[2]   # destination for the .xml/.bin files

    # Locate the bundled SSD v2 transformations config shipped with openvino
    tf_front_dir = os.path.dirname(ov_mo_front.__file__)
    transformations_cfg = os.path.join(tf_front_dir, "tf", "ssd_v2_support.json")

    ov_model = mo.convert_model(
        os.path.join(models_dir, "frozen_inference_graph.pb"),
        compress_to_fp16=True,
        transformations_config=transformations_cfg,
        tensorflow_object_detection_api_pipeline_config=os.path.join(
            models_dir, "pipeline.config"
        ),
        reverse_input_channels=True,
    )
    os.makedirs(output_dir, exist_ok=True)
    ov.save_model(ov_model, os.path.join(output_dir, "ssdlite_mobilenet_v2.xml"))
    print("OpenVINO model conversion complete.")
  '';

  # One-shot shell script run by the systemd service below
  generateModelScript = pkgs.writeShellScript "generate-frigate-openvino-model" ''
    set -euo pipefail

    MODEL_XML="${openvinoModelDir}/ssdlite_mobilenet_v2.xml"
    if [ -f "$MODEL_XML" ]; then
      echo "OpenVINO model already present at $MODEL_XML — skipping conversion."
      exit 0
    fi

    TMP=$(mktemp -d)
    trap 'rm -rf "$TMP"' EXIT

    echo "Downloading SSDLite MobileNet v2 TensorFlow model..."
    # TODO: verify integrity with sha256sum once a known-good hash is pinned;
    # the current approach trusts TLS on download.tensorflow.org for now.
    ${pkgs.wget}/bin/wget -q \
      "https://download.tensorflow.org/models/object_detection/ssdlite_mobilenet_v2_coco_2018_05_09.tar.gz" \
      -O "$TMP/model.tar.gz"
    tar xzf "$TMP/model.tar.gz" -C "$TMP"

    echo "Converting to OpenVINO IR format (this may take a minute)..."
    PYTHONPATH="${pkgs.frigate.pythonPath}" \
      ${pkgs.frigate.python.interpreter} ${convertScript} \
        "$TMP/ssdlite_mobilenet_v2_coco_2018_05_09" \
        "${openvinoModelDir}"

    echo "OpenVINO model ready at ${openvinoModelDir}."
  '';
in
{
  # Generate the OpenVINO model files on first boot (they cannot be pre-built by
  # nixpkgs because the conversion requires downloading a TensorFlow checkpoint).
  systemd.services.frigate-openvino-model = {
    description = "Generate Frigate OpenVINO IR model on first boot";
    # Run before Frigate starts, but only needs to succeed once
    wantedBy = [ "multi-user.target" ];
    wants = [ "network-online.target" ];
    after = [ "network-online.target" ];
    before = [ "frigate.service" ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      # Run as the frigate user so generated model files are readable by frigate.service
      User = "frigate";
      Group = "frigate";
      StateDirectory = "frigate/openvino-model";
      ExecStart = generateModelScript;
    };
  };

  # Ensure Frigate waits for the model to be ready
  systemd.services.frigate = {
    wants = [ "frigate-openvino-model.service" ];
    after = [ "frigate-openvino-model.service" ];
  };

  services.frigate = {
    enable = true;
    hostname = "frigate.local";
    settings = {
      auth = {
        enabled = false;
      };
      mqtt = {
        enabled = true;
        host = "192.168.1.42";
        port = 1883;
        user = "frigate";
        # TODO: migrate to agenix secret before going to production
        password = "qImHbKqI6AQF";
      };

      cameras = {
        tapo_azul = {
          ffmpeg = {
            inputs = [
              {
                # Main stream for recording (high quality)
                path = "rtsp://${cameraUser}:${cameraPassword}@${cameraIp}/stream1";
                roles = [ "record" ];
              }
              {
                # Sub-stream for detection (lower CPU usage)
                path = "rtsp://${cameraUser}:${cameraPassword}@${cameraIp}/stream2";
                roles = [ "detect" ];
              }
            ];
          };

          detect = {
            enabled = true;
            width = 1280;
            height = 720;
            fps = 5;
          };

          record = {
            enabled = true;
            retain = {
              days = 7;
              mode = "motion";
            };
            events = {
              retain = {
                default = 14;
                mode = "motion";
              };
            };
          };

          motion = {
            mask = [ ];
          };
        };
      };

      detectors = {
        cpu = {
          type = "cpu";
          num_threads = 3;
        };
      };

<<<<<<< HEAD
      model = {
        path = "${openvinoModelDir}/ssdlite_mobilenet_v2.xml";
        labelmap_path = "${pkgs.frigate}/share/frigate/coco_91cl_bkgr.txt";
        input_tensor = "nhwc";
        input_pixel_format = "bgr";
        width = 300;
        height = 300;
      };

=======
>>>>>>> parent of 8b1ca03 (Merge pull request #8 from 0x766C70/copilot/optimize-graphics-intel-uhd)
      record = {
        enabled = true;
        retain = {
          days = 7;
          mode = "motion";
        };
      };
    };
  };
}
