s2r_do <- function(path, stop_on_error = TRUE, version = 19) {
  session <- s2rruntime::s2r_session(version = version)
  s2rcmds::s2r_register_commands(session)
  s2rruntime::s2r_execute_file(session, path, stop_on_error = stop_on_error)
}
