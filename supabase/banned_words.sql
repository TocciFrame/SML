insert into public.banned_words (word) values
  -- profanity
  ('fuck'), ('shit'), ('bitch'), ('bastard'), ('asshole'), ('dumbass'),
  ('cunt'), ('whore'), ('slut'), ('douchebag'), ('piss off'), ('stfu'),
  ('sybau'),
  -- slurs and hate
  ('nigger'), ('nigga'), ('faggot'), ('tranny'), ('kill all'), ('white power'),
  -- threats and harassment
  ('kill yourself'), ('kill your self'), ('go kill yourself'), ('hang yourself'),
  ('hope you die'), ('you should die'), ('i will kill you'), ('i''ll kill you'),
  ('i know where you live'), ('i will find you'), ('nobody likes you'),
  ('everyone hates you'), ('you are worthless'), ('you''re worthless'),
  -- sexual content and solicitation
  ('send nudes'), ('nude pics'), ('nudes'), ('onlyfans'), ('sexting'),
  -- spam and scams
  ('http://'), ('https://'), ('www.'), ('bit.ly'), ('click here'), ('free money'),
  ('viagra'), ('casino'), ('crypto giveaway'), ('telegram.me'), ('t.me/'), ('wa.me/')
on conflict (word) do nothing;