let
  user1 = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAICOV+NYti5cxaMQhluZxzLYRim+EkroOzzhFkVhkTJih root@azul";
  user2 = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJjhXY6k35R5uEcI1agihEFjee9vjE69v8dpxa4o8Y9b vlp@azul";
in
{
  "mail.age".publicKeys = [ user1 user2 ];
  "ntfy.age".publicKeys = [ user1 user2 ];

}

