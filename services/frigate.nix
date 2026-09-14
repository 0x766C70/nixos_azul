{ pkgs, ... }:
let
  cameraUser = "azul_tapo";
  cameraPassword = "hmiME4jpNTcU14BSS4BD";
  cameraIp = "192.168.2.22";
  detectSize = 640;
  modelName = "yolo_nas_s";
  modelPath = "/var/lib/frigate/models/${modelName}.xml";
in
{
  services.frigate = {
    enable = true;
    hostname = "frigate.local";
    vaapiDriver = "iHD";
    settings = {
      auth = {
        enabled = true;
      };
      mqtt = {
        enabled = true;
        host = "mqtt.766c70.com";
        port = 1883;
        user = "frigate";
        password = "qImHbKqI6AQF";
      };
      #detectors = {
      #  ov = {
      #    type = "openvino";
      #    device = "GPU";
      #    model = {
      #      path = modelPath;
      #    };
      #  };
      #};
      #model = {
      #  model_type = "yolonas";
      #  path = modelPath;
      #  width = detectSize;
      #  height = detectSize;
      #  input_pixel_format = "bgr";
      #  input_tensor = "nchw";
      #  labelmap_path = "${pkgs.frigate}/share/frigate/labelmap.txt";
      #};
      semantic_search = {
        enabled = false;
      };
      face_recognition = {
        enabled = false;
      };
      lpr = {
        enabled = false;
      };
      audio_transcription = {
        enabled = false;
      };
      record = {
        enabled = true;
        retain = {
          days = 3;
          mode = "motion";
        };
      };
      cameras = {
        tapo_azul = {
          ffmpeg = {
            hwaccel_args = "preset-vaapi"; # Offload H.264/H.265 decoding to Intel iGPU via VA-API

            inputs = [
              {
                path = "rtsp://${cameraUser}:${cameraPassword}@${cameraIp}/stream1";
                roles = [ "record" ];
              }
              {
                path = "rtsp://${cameraUser}:${cameraPassword}@${cameraIp}/stream2";
                roles = [ "detect" ]; # live view only; ML detection disabled below
              }
            ];
          };
          detect = {
            enabled = true;
            width = 1280;
            height = 720;
            fps = 5;
          };
          objects = {
            track = [ "person" ]; # Customize this list
            filters = {
              person = {
                min_area = 5000; # Ignore tiny "person" blobs (noise)
                threshold = 0.8; # Confidence score (0.0 - 1.0)
              };
            };
          };
          motion = {
            enabled = true;
            mask = [ ];
          };
        };
      };
    };
  };
  users.users.frigate.extraGroups = [ "video" "render" ];
  systemd.tmpfiles.rules = [
    "d /var/lib/frigate/models 0755 root root -"
  ];
}
