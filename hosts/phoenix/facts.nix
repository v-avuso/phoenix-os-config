# What is specific to this computer. Shared by both SSD installations.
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
}
