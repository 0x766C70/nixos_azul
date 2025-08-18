{
  config,
  pkgs,
  ...
}:
{
  age.secrets.mail = {                                                                                                                                       
    file = ../secrets/mail.age;
  };                                   

  programs.msmtp = {
    enable = true;
    accounts.default = {
      host = "smtp.fdn.fr";
      from = "azul@vlp.fdn.fr";
      user = "azul@vlp.fdn.fr";
      passwordeval = "$(cat ${config.age.secrets.mail.path})";
    };
  };
}


