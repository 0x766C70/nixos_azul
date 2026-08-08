{ ... }:
let
  cameraUser = "azul_tapo";
  # TODO: migrate to agenix secret before going to production
  cameraPassword = "hmiME4jpNTcU14BSS4BD";
  cameraIp = "192.168.2.22";
in
{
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
                # Sub-stream required for detect pipeline (low resolution)
                path = "rtsp://${cameraUser}:${cameraPassword}@${cameraIp}/stream2";
                roles = [ "detect" ];
              }
            ];
          };

	  detect = {
	    enabled = false;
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
