{ options, ... }:
let
  # A fresh Vivaldi profile resets the address-bar provider on first search.
  # Recommend Google while allowing users to choose another engine.
  search = {
    DefaultSearchProviderEnabled = true;
    DefaultSearchProviderName = "Google";
    DefaultSearchProviderKeyword = "g";
    DefaultSearchProviderSearchURL = "https://www.google.com/search?q={searchTerms}";
  };
in
{
  config =
    if options ? system.defaults.CustomUserPreferences then
      { system.defaults.CustomUserPreferences."com.vivaldi.Vivaldi" = search; }
    else
      { environment.etc."vivaldi/policies/recommended/search.json".text = builtins.toJSON search; };
}
