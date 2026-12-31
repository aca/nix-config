{
  # Recommend reduced rendering at low battery without forcing a browser restart.
  environment.etc."vivaldi/policies/recommended/battery.json".text = builtins.toJSON {
    BatterySaverModeAvailability = 1;
  };
}
