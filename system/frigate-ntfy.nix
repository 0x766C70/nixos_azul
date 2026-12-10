# Alertes de détection Frigate -> ntfy (topic "frigate", user azul).
#
# Frigate 0.17 n'a plus de provider ntfy natif (seulement webpush/MQTT), donc
# ce service poll l'API locale toutes les 20 s et poste chaque NOUVEL
# événement sur https://ntfy.766c70.com/frigate. Léger : uniquement du JSON en
# local, aucun transfert de média.
#
# Secret frigate-ntfy.age = JSON { url, topic, user, password } (topic frigate,
# user azul avec droit d'écriture sur ce topic).
{ config, pkgs, ... }:
{
  age.secrets.frigate-ntfy = {
    file = ../secrets/frigate-ntfy.age;
    owner = "frigate-ntfy";
    group = "frigate-ntfy";
    mode = "0400";
  };

  users.users.frigate-ntfy = {
    isSystemUser = true;
    group = "frigate-ntfy";
    home = "/var/lib/frigate-ntfy";
  };
  users.groups.frigate-ntfy = { };

  systemd.services.frigate-ntfy = {
    description = "Post frigate detection events to ntfy topic frigate";
    after = [ "network-online.target" "frigate.service" ];
    wants = [ "network-online.target" ];
    path = [ pkgs.curl pkgs.jq pkgs.coreutils ];
    script = ''
      set -euo pipefail
      STATE=/var/lib/frigate-ntfy
      SECRET=${config.age.secrets.frigate-ntfy.path}

      URL=$(jq -r .url "$SECRET")
      TOPIC=$(jq -r .topic "$SECRET")
      USER=$(jq -r .user "$SECRET")
      PASS=$(jq -r .password "$SECRET")

      # Premier lancement : on initialise le curseur sans notifier l'historique
      if [ ! -f "$STATE/last" ]; then
        date +%s > "$STATE/last"
        echo "frigate-ntfy: init cursor to $(cat "$STATE/last"), no backlog sent"
        exit 0
      fi
      LAST=$(cat "$STATE/last")

      EVENTS=$(curl -sf "http://127.0.0.1:5000/api/events?after=$LAST&limit=100" || echo '[]')
      MAX=$(echo "$EVENTS" | jq -r '[.[].start_time] | max // 0')

      echo "$EVENTS" | jq -c '.[]' | while read -r ev; do
        ID=$(echo "$ev" | jq -r .id)
        CAM=$(echo "$ev" | jq -r .camera)
        LABEL=$(echo "$ev" | jq -r '.label // "object"')
        START=$(echo "$ev" | jq -r .start_time)
        HAS_CLIP=$(echo "$ev" | jq -r .has_clip)
        PRIO="default"
        [ "$LABEL" = "person" ] && PRIO="high"
        TITLE="Frigate : $LABEL détecté ($CAM)"
        MSG="$(date -d "@$START" '+%H:%M:%S') — $LABEL sur $CAM (clip: $HAS_CLIP)"
        curl -sf -u "$USER:$PASS" \
          -H "Title: $TITLE" \
          -H "Priority: $PRIO" \
          -H "Tags: rotating_light,camera" \
          -H "Click: http://azul.vlpnet.hs.766c70.com/" \
          -d "$MSG" \
          "$URL/$TOPIC" >/dev/null \
          || echo "frigate-ntfy: echec post event $ID" >&2
      done

      if [ "$MAX" != "0" ] && [ "$MAX" != "null" ]; then
        echo "$MAX" > "$STATE/last"
      fi
    '';
    serviceConfig = {
      Type = "oneshot";
      User = "frigate-ntfy";
      Group = "frigate-ntfy";
      StateDirectory = "frigate-ntfy";
      StateDirectoryMode = "0700";
      UMask = "0077";
      NoNewPrivileges = true;
      PrivateTmp = true;
      ProtectSystem = "strict";
      ProtectHome = true;
      CapabilityBoundingSet = "";
      RestrictAddressFamilies = [ "AF_INET" "AF_INET6" ];
    };
  };

  systemd.timers.frigate-ntfy = {
    wantedBy = [ "timers.target" ];
    timerConfig = {
      OnBootSec = "30s";
      OnUnitActiveSec = "20s"; # poll léger de l'API, latence max ~20 s
      AccuracySec = "2s";
    };
  };
}
