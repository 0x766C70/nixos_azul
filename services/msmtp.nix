{
  config,
  pkgs,
  ...
}:
{
  age.secrets.mail = {                                                                                                                                       
    file = ../secrets/mail.age;
    owner = "vlp";
  };                                   

  programs.msmtp = {
    enable = true;
    accounts.default = {
      auth = true;
      tls = true;
      tls_starttls = true;
      port = 587;
      host = "mail.infomaniak.com";
      from = "monitoring@766c70.com";
      user = "monitoring@766c70.com";
      passwordeval = "cat ${config.age.secrets.mail.path}";
    };
  };
}


