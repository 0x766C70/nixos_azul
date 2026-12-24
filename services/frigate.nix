# Frigate NVR — 1 caméra TAPO, détection via VA-API (Intel iGPU).
#
# Secrets (agenix) :
#   - frigate-camera.age : FRIGATE_CAMERA_PASSWORD=... (mot de passe RTSP de la caméra)
# Il est injecté via EnvironmentFile et référencé dans la config par
# {FRIGATE_CAMERA_PASSWORD} — Frigate 0.17 substitue les variables
# d'environnement (préfixe FRIGATE_) avec la syntaxe Python str.format,
# donc {VAR} et PAS ${VAR}.
# MQTT est volontairement désactivé (non utilisé pour le moment).
{ config
, inputs
, pkgs
, ...
}:
let
  cameraUser = "azul_tapo";
  cameraIp = "192.168.2.22";
  # Noms des caméras (doivent matcher les clés de settings.cameras ci-dessous)
  cameraNames = [ "tapo_azul" ];
  # Modèle OpenVINO IR pour le détecteur GPU : ssdlite_mobilenet_v2 COCO (FP16),
  # entrée [1,300,300,3] uint8 NHWC/BGR, sortie unique [1,1,100,7] (NMS embarqué).
  # Miroir Hugging Face du modèle Open Model Zoo (storage.openvinotoolkit.org est
  # mort — le paquet nixpkgs frigate-openvino-model télécharge une page d'erreur).
  # Hash vérifiés contre le SHA256SUMS publié dans le repo HF.
  # frigate 0.18 ne shippe plus coco_91cl_bkgr.txt : on le reconstruit à partir
  # du labelmap 0-based embarqué (0=person, ...) en ajoutant __background__ en
  # ligne 0 — le modèle OpenVINO ssdlite_mobilenet_v2 prédit des classes 1..91.
  coco91Labelmap = pkgs.writeText "coco_91cl_bkgr.txt" (
    let
      lm = builtins.readFile "${inputs.nixpkgs-unstable.legacyPackages.${pkgs.stdenv.hostPlatform.system}.frigate}/share/frigate/labelmap.txt";
      lines = builtins.filter (l: builtins.isString l && l != "") (builtins.split "\n" lm);
      # labelmap embarqué est indexé ("0  person") ; on ne garde que le label
      labels = map (l: let w = builtins.filter (x: builtins.isString x && x != "") (builtins.split "[ ]+" l); in builtins.concatStringsSep " " (builtins.tail w)) lines;
    in
    "__background__\n" + builtins.concatStringsSep "\n" labels + "\n"
  );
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
  # ── secrets ────────────────────────────────────────────────────────────────
  age.secrets.frigate-camera = {
    file = ../secrets/frigate-camera.age;
    owner = "frigate";
    group = "frigate";
    mode = "0400";
  };
  # Mot de passe du user MQTT "frigate" sur le broker mosquitto de maison
  # (même valeur que le secret agenix mqtt_frigate côté maison).
  age.secrets.frigate-mqtt = {
    file = ../secrets/frigate-mqtt.age;
    owner = "frigate";
    group = "frigate";
    mode = "0400";
  };
  # Mot de passe du user "ha" (role viewer) de l'UI frigate, utilisé par
  # l'intégration Home Assistant. Stocké chiffré uniquement — à lire avec :
  #   sudo cat /run/agenix/frigate-ha
  age.secrets.frigate-ha = {
    file = ../secrets/frigate-ha.age;
    owner = "root";
    group = "root";
    mode = "0400";
  };
  services.frigate = {
    enable = true;
    # frigate 0.18.x + ffmpeg 9 pris sur nixpkgs-unstable (stable 26.05 = 0.17.2 / ffmpeg 8)
    package = inputs.nixpkgs-unstable.legacyPackages.${pkgs.stdenv.hostPlatform.system}.frigate;
    hostname = "frigate.local";
    vaapiDriver = "iHD";
    # Les variables d'env des secrets ne sont pas dispo au build time :
    # on fournit des valeurs bidons pour la validation de la config.
    preCheckConfig = ''
      export FRIGATE_CAMERA_PASSWORD="check-only"
      export FRIGATE_MQTT_PASSWORD="check-only"
    '';
    settings = {
      auth = {
        enabled = true;
      };
      # MQTT vers le broker mosquitto de maison (user "frigate", ACL
      # readwrite frigate/#), via Tailscale. Le port 1883 doit être ouvert
      # sur tailscale0 côté maison. Le mot de passe vient du secret agenix
      # frigate-mqtt.age (FRIGATE_MQTT_PASSWORD).
      mqtt = {
        enabled = true;
        host = "100.64.0.14"; # maison, IP tailscale
        port = 1883;
        topic_prefix = "frigate";
        client_id = "frigate-azul";
        user = "frigate";
        password = "{FRIGATE_MQTT_PASSWORD}";
      };
      # Détection d'objets sur l'iGPU Intel via OpenVINO (device GPU) :
      # décharge le CPU (avant : détecteur TFLite CPU avec warning).
      # Runtimes nécessaires déjà installés (hardware.graphics.extraPackages :
      # intel-compute-runtime + vpl-gpu-rt) ; frigate a accès à /dev/dri via
      # le groupe "render" (module) + "video" (extraGroups ci-dessous).
      detectors = {
        ov = {
          type = "openvino";
          device = "GPU";
        };
      };
      # Modèle de détection associé : sans bloc `model` explicite, frigate 0.17
      # ne fournit de modèle par défaut que pour cpu/edgetpu → un détecteur
      # openvino crash (os.path.isfile(None)) et plus aucune frame n'est lue.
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
      ffmpeg = {
        # ffmpeg-headless 9.x (unstable) — décodage VA-API iGPU
        path = inputs.nixpkgs-unstable.legacyPackages.${pkgs.stdenv.hostPlatform.system}.ffmpeg-headless;
        # frigate 0.18 a supprimé le preset "preset-vaapi" ; chaîne VA-API
        # explicite pour le décodage iGPU Intel, au niveau global (sinon la
        # valeur par défaut "auto" déclenche un sondage MediaMTX :1984 qui
        # échoue et logue un WARNING "Did not detect hwaccel" à chaque start).
        # PAS de -hwaccel_output_format vaapi : sinon les frames restent en
        # format "vaapi" et les filtres de frigate (fps/scale en software)
        # plantent (ffmpeg crashe, "no frame has been received"). Sans
        # output_format, ffmpeg fait la copie GPU->RAM automatiquement.
        hwaccel_args = "-hwaccel_flags allow_profile_mismatch -hwaccel vaapi -hwaccel_device /dev/dri/renderD128";
      };
      cameras = {
        tapo_azul = {
          ffmpeg = {
            # hwaccel_args défini au niveau global (bloc ffmpeg ci-dessus)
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
                min_area = 5000; # ignore les petits blobs (bruit)
                threshold = 0.8; # score de confiance (0.0 - 1.0)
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

  # Injecte les secrets agenix (format KEY=value) dans l'environnement de frigate
  systemd.services.frigate.serviceConfig.EnvironmentFile = [
    config.age.secrets.frigate-camera.path
    config.age.secrets.frigate-mqtt.path
  ];

  # Nettoyage des segments SHM obsolètes AVANT le démarrage (préfixe "+" =
  # exécuté en root). Après un crash / kill -9, frigate rouvre les segments
  # /dev/shm existants tels quels (FileExistsError) ; si leur taille ne
  # correspond plus à celle attendue (ex 320x320x3 d'un ancien modèle vs
  # 300x300x3 actuel), SharedMemoryFrameManager.get() retourne None à chaque
  # frame → "Failed to get frame ... from SHM" et detection_fps = 0.
  systemd.services.frigate.serviceConfig.ExecStartPre = [
    ("+${pkgs.writeShellScript "frigate-clean-stale-shm" ''
      ${builtins.concatStringsSep "\n" (
        map (c: "rm -f /dev/shm/${c} /dev/shm/out-${c} /dev/shm/${c}_frame*") cameraNames
      )}
    ''}")
  ];

  # Le module ajoute déjà "render" ; "video" donne accès aux devices vidéo
  users.users.frigate.extraGroups = [ "video" ];
}
