{
  "999-allow-outbound-observation" = {
    name = "999-allow-outbound-observation";
    # Without a date the daemon logs two warnings per connection.
    created = "2026-01-01T00:00:00Z";
    description = "Allow and record outbound connections during passive observation; no outbound policy is enforced.";
    enabled = true;
    action = "allow";
    duration = "always";
    operator = {
      type = "regexp";
      operand = "process.path";
      data = ".*";
    };
  };
}
