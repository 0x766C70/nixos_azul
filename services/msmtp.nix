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
  #age.identityPaths = [ "/root/.ssh/id_ed25519" ];

  programs.msmtp = {
    enable = true;
    accounts.default = {
      auth = "on";
      tls = "on";
      host = "mail.infomaniak.com";
      from = "monitoring@766c70.com";
      user = "monitoring@766c70.com";
      passwordeval = "cat ${config.age.secrets.mail.path}";
    };
  };
}


