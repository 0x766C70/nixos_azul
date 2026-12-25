# frigate — NVR (caméra TAPO, VA-API iGPU, OpenVINO, MQTT maison)
{ config
, inputs
, pkgs
, ...
}:
let
  cameraUser = "azul_tapo";
  cameraIp = "192.168.2.22";
  cameraNames = [ "tapo_azul" ];
  # ── labelmap COCO 91 ──
  coco91Labelmap = pkgs.writeText "coco_91cl_bkgr.txt" (
    let
      lm = builtins.readFile "${inputs.nixpkgs-unstable.legacyPackages.${pkgs.stdenv.hostPlatform.system}.frigate}/share/frigate/labelmap.txt";
      lines = builtins.filter (l: builtins.isString l && l != "") (builtins.split "\n" lm);
      labels = map (l: let w = builtins.filter (x: builtins.isString x && x != "") (builtins.split "[ ]+" l); in builtins.concatStringsSep " " (builtins.tail w)) lines;
    in
    "__background__\n" + builtins.concatStringsSep "\n" labels + "\n"
  );
  # ── modèle OpenVINO (ssdlite_mobilenet_v2 FP16) ──
  ovModel = pkgs.runCommand "frigate-openvino-model" { } ''
    mkdir -p $out
    cp ${pkgs.fetchurl {
      url = "https://huggingface.co/Advantech-EIOT/Intel_ssdlite_mobilenet_v2_FP16/resolve/main/ssdlite_mobilenet_v2.xml";
      hash = "sha256-Epj/wKsf+VW//4VYfnvP1eaXMJJfIyVTth/HVM8q91U=";
    }} $out/ssdlite_mobilenet_v2.xml
    cp ${pkgs.fetchurl {
      url = "https://huggingface.co/Advantech-EIOT/Intel_ssdlite_mobilenet_v2_FP16/resolve/main/ssdlite_mobilenet_v2.bin";
      hash = "sha256-6a5hSZtAEUT2+jvAh4XVW9+7ircGtYyHB1WDDMBGY9M=";
    }} $out/ssdlite_mobilenet_v2.bin
  '';
in
{
  # ── secrets ──
  age.secrets.frigate-camera = {
    file = ../secrets/frigate-camera.age;
    owner = "frigate";
    group = "frigate";
    mode = "0400";
  };
  age.secrets.frigate-mqtt = {
    file = ../secrets/frigate-mqtt.age;
    owner = "frigate";
    group = "frigate";
    mode = "0400";
  };
  age.secrets.frigate-ha = {
    file = ../secrets/frigate-ha.age;
    owner = "root";
    group = "root";
    mode = "0400";
  };
  services.frigate = {
    enable = true;
    package = inputs.nixpkgs-unstable.legacyPackages.${pkgs.stdenv.hostPlatform.system}.frigate;
    hostname = "frigate.local";
    vaapiDriver = "iHD";
    preCheckConfig = ''
      export FRIGATE_CAMERA_PASSWORD="check-only"
      export FRIGATE_MQTT_PASSWORD="check-only"
    '';
    settings = {
      auth = {
        enabled = true;
      };
      # ── MQTT (broker maison) ──
      mqtt = {
        enabled = true;
        host = "100.64.0.14"; # maison
        port = 1883;
        topic_prefix = "frigate";
        client_id = "frigate-azul";
        user = "frigate";
        password = "{FRIGATE_MQTT_PASSWORD}";
      };
      # ── détecteur OpenVINO (iGPU) ──
      detectors = {
        ov = {
          type = "openvino";
          device = "GPU";
        };
      };
      # ── modèle ──
      model = {
        path = "${ovModel}/ssdlite_mobilenet_v2.xml";
        labelmap_path = "${coco91Labelmap}";
        width = 300;
        height = 300;
        input_tensor = "nhwc";
        input_pixel_format = "bgr";
        input_dtype = "int";
        model_type = "ssd";
      };
      semantic_search.enabled = false;
      face_recognition.enabled = false;
      lpr.enabled = false;
      audio_transcription.enabled = false;
      record = {
        enabled = true;
        retain = {
          days = 3;
          mode = "motion";
        };
      };
      # ── ffmpeg (VA-API iGPU) ──
      ffmpeg = {
        path = inputs.nixpkgs-unstable.legacyPackages.${pkgs.stdenv.hostPlatform.system}.ffmpeg-headless;
        hwaccel_args = "-hwaccel_flags allow_profile_mismatch -hwaccel vaapi -hwaccel_device /dev/dri/renderD128";
      };
      # ── caméras ──
      cameras = {
        tapo_azul = {
          ffmpeg = {
            inputs = [
              {
                path = "rtsp://${cameraUser}:{FRIGATE_CAMERA_PASSWORD}@${cameraIp}/stream1";
                roles = [ "record" ];
              }
              {
                path = "rtsp://${cameraUser}:{FRIGATE_CAMERA_PASSWORD}@${cameraIp}/stream2";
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
          objects = {
            track = [ "person" ];
            filters = {
              person = {
                min_area = 5000;
                threshold = 0.8;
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

  # ── env secrets ──
  systemd.services.frigate.serviceConfig.EnvironmentFile = [
    config.age.secrets.frigate-camera.path
    config.age.secrets.frigate-mqtt.path
  ];

  # ── nettoyage des segments SHM /dev/shm au démarrage ──
  systemd.services.frigate.serviceConfig.ExecStartPre = [
    ("+${pkgs.writeShellScript "frigate-clean-stale-shm" ''
      ${builtins.concatStringsSep "\n" (
        map (c: "rm -f /dev/shm/${c} /dev/shm/out-${c} /dev/shm/${c}_frame*") cameraNames
      )}
    ''}")
  ];

  # ── groupes frigate ──
  users.users.frigate.extraGroups = [ "video" ];
}
