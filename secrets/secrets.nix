let
  # ── clés publiques ──
  user1 = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAICOV+NYti5cxaMQhluZxzLYRim+EkroOzzhFkVhkTJih root@azul";
  user2 = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJjhXY6k35R5uEcI1agihEFjee9vjE69v8dpxa4o8Y9b vlp@azul";
in
{
  # ── secrets (clés autorisées) ──
  "mail.age".publicKeys = [ user1 user2 ];
  "ntfy.age".publicKeys = [ user1 user2 ];
  "frigate-camera.age".publicKeys = [ user1 user2 ];
  "ntfy_azul.age".publicKeys = [ user1 user2 ];
  "vaultwarden.age".publicKeys = [ user1 user2 ];
  "radicale-users.age".publicKeys = [ user1 user2 ];
  "backup-hdd.age".publicKeys = [ user1 user2 ];
  "frigate-backup-key.age".publicKeys = [ user1 user2 ];
  "frigate-ntfy.age".publicKeys = [ user1 user2 ];
  "frigate-mqtt.age".publicKeys = [ user1 user2 ];
  "frigate-ha.age".publicKeys = [ user1 user2 ];
  "prom.age".publicKeys = [ user1 user2 ];

}

