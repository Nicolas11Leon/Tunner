/// Opens a directory path in the operating system's file explorer.
///
/// The path is supplied by the filesystem repository after sandbox validation.
abstract interface class ISystemExplorerLauncher {
  Future<bool> openDirectory(String directoryPath);
}
