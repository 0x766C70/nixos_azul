{ ... }:
let
  cameraUser = "azul_tapo";
  cameraPassword = "hmiME4jpNTcU14BSS4BD";
  cameraIp = "192.168.2.22";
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
        host = "192.168.1.42";
        port = 1883;
        user = "frigate";
        password = "qImHbKqI6AQF";
      };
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
   		 path = "rtsp://${cameraUser}:${cameraPassword}@${cameraIp}/stream2";  # sub-stream
		 roles = [ "detect" ];
	      }
            ];
          };
          detect = {
            enabled = false;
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
          review = {
            alerts = {
              enabled = true;
            };
            detections = {
              enabled = false;
            };
            genai = {
              enabled = false;
            };
          };
          motion = {
            enabled = true;
            mask = [ ];
          };
        };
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
  users.users.frigate.extraGroups = [ "video" ];
}
