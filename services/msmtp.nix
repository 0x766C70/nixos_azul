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
      port = 587;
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
}
