# msmtp — envoi de mail système via Infomaniak (587, STARTTLS)
{ config
, pkgs
, ...
}:
{
  # ── secret mail ──
  age.secrets.mail = {
    file = ../secrets/mail.age;
    owner = "root";
    group = "users";
    mode = "0440";
  };

  # ── msmtp ──
  programs.msmtp = {
    enable = true;
    defaults = {
      auth = true;
      tls = true;
      tls_starttls = true;
      tls_certcheck = true;
      port = 587;
      timeout = 15;
      tls_trust_file = "/etc/ssl/certs/ca-certificates.crt";
      syslog = true;
    };
    accounts.default = {
      host = "mail.infomaniak.com";
      from = "monitoring@766c70.com";
      user = "monitoring@766c70.com";
      passwordeval = "cat ${config.age.secrets.mail.path}";
    };
  };

  # ── permissions /etc/msmtprc ──
  environment.etc."msmtprc" = {
    mode = "0640";
    group = "users";
  };
}
