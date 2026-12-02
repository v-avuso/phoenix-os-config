wow_process_present() {
  local pattern=$1 processes
  processes=$(ps -u "$(id -u)" -o comm=) || return 2
  grep -Eixq "$pattern" <<< "$processes"
}

wow_game_running() {
  wow_process_present 'Wow(-64|T|B|Classic|ClassicT|ClassicB)?\.exe'
}
