# MSMTP — envoi de mail système via Infomaniak (SMTP 587, STARTTLS).
#
# Le mot de passe est stocké dans le secret agenix mail.age (un seul mot de
# passe, avec newline final) et lu à l'envoi via passwordeval : il n'apparaît
# jamais dans le /etc/msmtprc généré.
{ config
, pkgs
, ...
}:
{
  age.secrets.mail = {
    file = ../secrets/mail.age;
    # root (sendmail système) et vlp (envoi manuel) doivent pouvoir lire le
    # secret ; 0440 évite que les autres users ne le lisent.
    # Note: vlp's primary group is "users" (gid 100), there is no "vlp" group.
    owner = "root";
    group = "users";
    mode = "0440";
  };

  programs.msmtp = {
    enable = true;
    defaults = {
      auth = true;
      tls = true;
      tls_starttls = true;
      # tls_certcheck est on par défaut (gnutls vérifie la chaîne Sectigo) —
      # on le laisse explicite pour documenter qu'on ne le désactive jamais.
      tls_certcheck = true;
      port = 587;
      # Timeout réseau : sans ça (défaut 0 = infini), un SMTP qui ne répond
      # pas bloque indéfiniment les services système qui envoient via sendmail.
      timeout = 15;
      # Chemin des CA sur NixOS ; sans ça msmtp échoue avec
      # "no trusted certificates" (gnutls ne trouve pas le bundle par défaut)
      tls_trust_file = "/etc/ssl/certs/ca-certificates.crt";
      syslog = true; # loggue chaque envoi dans le journal
    };
    accounts.default = {
      host = "mail.infomaniak.com";
      from = "monitoring@766c70.com";
      user = "monitoring@766c70.com";
      passwordeval = "cat ${config.age.secrets.mail.path}";
    };
  };

  # Le module nixpkgs génère /etc/msmtprc en 0777 (défaut environment.etc) :
  # n'importe quel user local pourrait lire la config du compte SMTP.
  # 0640 root:users — root (sendmail système) et vlp (envoi manuel, groupe
  # users) peuvent toujours l'utiliser, les autres non. Le mot de passe reste
  # hors du fichier (passwordeval) et le secret agenix est déjà 0440 root:users.
  environment.etc."msmtprc" = {
    mode = "0640";
    group = "users";
  };
}
