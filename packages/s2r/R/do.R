s2r_do <- function(path, stop_on_error = TRUE, version = 19, output_dir = NULL) {
  session <- s2rruntime::s2r_session(version = version, output_dir = output_dir)
  s2rcmds::s2r_register_commands(session)
  s2rruntime::s2r_execute_file(session, path, stop_on_error = stop_on_error)
}
