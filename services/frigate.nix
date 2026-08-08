{ config
, pkgs
, lib
, ...
}:
let
  cameraUser = "azul_tapo";
  # TODO: migrate to agenix secret before going to production
  cameraPassword = "hmiME4jpNTcU14BSS4BD";
  cameraIp = "192.168.2.22";

  openvinoModelDir = pkgs.runCommand "frigate-openvino-model" { } ''
    mkdir -p $out
    cp ${../model/ssdlite_mobilenet_v2.xml} $out/ssdlite_mobilenet_v2.xml
    cp ${../model/coco_91cl_bkgr.txt} $out/coco_91cl_bkgr.txt
  '';
in
{
  systemd.services.frigate.serviceConfig.AmbientCapabilities = [ "CAP_PERFMON" ];
  systemd.services.frigate.serviceConfig.CapabilityBoundingSet = [ "CAP_PERFMON" ];
  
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
            hwaccel_args = "preset-vaapi"; # Offload H.264/H.265 decoding to Intel iGPU via VA-API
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
        ov = {
          type = "openvino";
          device = "GPU";
        };
      };
      model = {
        path = "${openvinoModelDir}/ssdlite_mobilenet_v2.xml";
        labelmap_path = "${openvinoModelDir}/coco_91cl_bkgr.txt";
        input_tensor = "nhwc";
        input_pixel_format = "bgr";
        width = 300;
        height = 300;
      };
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
