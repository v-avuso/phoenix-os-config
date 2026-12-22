# What the generated hardware file cannot know: monitors and device addresses.
{
  phoenix.host.monitors = [
    {
      output = "DP-1";
      mode = "3840x2160@144";
      position = "0x0";
      scale = 1.6;
      firstWorkspace = 1;
    }
    {
      output = "HDMI-A-2";
      mode = "3840x2160@240";
      position = "2400x0";
      scale = 1.6;
      firstWorkspace = 6;
      primary = true;
    }
    {
      output = "DP-2";
      mode = "3840x2160@144.05";
      position = "4800x0";
      scale = 1.6;
      firstWorkspace = 11;
    }
  ];

  phoenix.hardware = {
    audio = {
      card = "0000:10:00.6";
      unusedCard = "0000:01:00.1";
    };
    mouseDebounce.serial = "Razer_Razer_Viper_V2_Pro_000000000000";
    # Left LG 27GN950.
    monitorResignal = {
      output = "DP-1";
      usbSerial = "010NTEPE3236";
    };
    # Port of the right LG ULTRAGEAR+.
    monitorUsbRecovery.controller = "0000:10:00.3";
  };
}
