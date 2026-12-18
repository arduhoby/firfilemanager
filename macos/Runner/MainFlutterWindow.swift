import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    // Dart's main() gets the command line, so a scheduled SmartSync run
    // (`--run-sync-id <id>`, started by launchd) reaches it.
    let project = FlutterDartProject()
    project.dartEntrypointArguments = Array(CommandLine.arguments.dropFirst())
    let flutterViewController = FlutterViewController(project: project)
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)

    let elevatedChannel = FlutterMethodChannel(
      name: "fir_file_manager/elevated_operations",
      binaryMessenger: flutterViewController.engine.binaryMessenger
    )
    elevatedChannel.setMethodCallHandler { call, result in
      guard call.method == "execute",
            let arguments = call.arguments as? [String: Any],
            let operation = arguments["operation"] as? String,
            let sources = arguments["sources"] as? [String],
            let targets = arguments["targets"] as? [String],
            ["copy", "delete", "mkdir"].contains(operation),
            !sources.isEmpty else {
        result(FlutterError(code: "invalid_request", message: "Geçersiz yetkili işlem isteği.", details: nil))
        return
      }
      if operation == "copy" && targets.count != sources.count {
        result(FlutterError(code: "invalid_request", message: "Kaynak/hedef sayısı uyuşmuyor.", details: nil))
        return
      }
      if operation != "copy" && !targets.isEmpty {
        result(FlutterError(code: "invalid_request", message: "Bu işlem hedef yolu kabul etmez.", details: nil))
        return
      }

      DispatchQueue.global(qos: .userInitiated).async {
        do {
          let command = try Self.elevatedCommand(
            operation: operation,
            sources: sources,
            targets: targets
          )
          let appleScriptCommand = command
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
          let process = Process()
          process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
          process.arguments = ["-e", "do shell script \"\(appleScriptCommand)\" with administrator privileges"]
          try process.run()
          process.waitUntilExit()
          DispatchQueue.main.async {
            if process.terminationStatus == 0 {
              result(true)
            } else {
              result(FlutterError(code: "authorization_failed", message: "Sistem yetkilendirmesi iptal edildi veya işlem başarısız oldu.", details: process.terminationStatus))
            }
          }
        } catch {
          DispatchQueue.main.async {
            result(FlutterError(code: "elevated_operation_failed", message: error.localizedDescription, details: nil))
          }
        }
      }
    }

    let folderPropertiesChannel = FlutterMethodChannel(
      name: "fir_file_manager/folder_properties",
      binaryMessenger: flutterViewController.engine.binaryMessenger
    )
    folderPropertiesChannel.setMethodCallHandler { call, result in
      guard call.method == "allocatedSize",
            let arguments = call.arguments as? [String: Any],
            let path = arguments["path"] as? String,
            !path.isEmpty else {
        result(FlutterError(code: "invalid_request", message: "Geçersiz klasör bilgisi isteği.", details: nil))
        return
      }
      DispatchQueue.global(qos: .utility).async {
        do {
          let size = try Self.allocatedTreeSize(path: path)
          DispatchQueue.main.async { result(size) }
        } catch {
          DispatchQueue.main.async {
            result(FlutterError(code: "metadata_failed", message: error.localizedDescription, details: nil))
          }
        }
      }
    }

    let fontsChannel = FlutterMethodChannel(
      name: "fir_file_manager/fonts",
      binaryMessenger: flutterViewController.engine.binaryMessenger
    )
    fontsChannel.setMethodCallHandler { call, result in
      guard call.method == "families" else {
        result(FlutterMethodNotImplemented)
        return
      }
      result(NSFontManager.shared.availableFontFamilies)
    }

    super.awakeFromNib()
  }

  private static func shellQuote(_ value: String) -> String {
    return "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
  }

  private static func elevatedCommand(
    operation: String,
    sources: [String],
    targets: [String]
  ) throws -> String {
    var commands: [String] = []
    for (index, source) in sources.enumerated() {
      try validateLocalPath(source, allowMissingLeaf: operation == "mkdir")
      switch operation {
      case "copy":
        let target = targets[index]
        try validateLocalPath(target, allowMissingLeaf: true)
        if target == source || target.hasPrefix(source + "/") {
          throw NSError(domain: "FirFileManager", code: 10, userInfo: [NSLocalizedDescriptionKey: "Hedef, kaynak klasörünün içinde olamaz."])
        }
        try validateSafeCopyTree(source)
        try validateSafeAncestors(of: target)
        let parent = (target as NSString).deletingLastPathComponent
        let name = (target as NSString).lastPathComponent
        let nonce = UUID().uuidString
        let temporary = (parent as NSString).appendingPathComponent(".\(name).fir-part-\(nonce)")
        let backup = (parent as NSString).appendingPathComponent(".\(name).fir-backup-\(nonce)")
        let quotedTarget = shellQuote(target)
        let quotedTemporary = shellQuote(temporary)
        let quotedBackup = shellQuote(backup)
        let cleanupCommand = "/bin/rm -rf \(quotedTemporary)"
        commands.append(
          "(trap \(shellQuote(cleanupCommand)) EXIT; /bin/mkdir -p \(shellQuote(parent))" +
          " && /usr/bin/ditto \(shellQuote(source)) \(quotedTemporary)" +
          " && if [ -e \(quotedTarget) ]; then /bin/mv \(quotedTarget) \(quotedBackup); fi" +
          " && (/bin/mv \(quotedTemporary) \(quotedTarget)" +
          " || { status=$?; [ ! -e \(quotedBackup) ] || /bin/mv \(quotedBackup) \(quotedTarget); exit $status; })" +
          " && ([ ! -e \(quotedBackup) ] || /bin/rm -rf \(quotedBackup)))"
        )
      case "delete":
        try validateSafeCopyTree(source)
        commands.append("/bin/rm -rf \(shellQuote(source))")
      case "mkdir":
        try validateSafeAncestors(of: source)
        commands.append("/bin/mkdir -p \(shellQuote(source))")
      default:
        throw NSError(domain: "FirFileManager", code: 2, userInfo: [NSLocalizedDescriptionKey: "Desteklenmeyen işlem."])
      }
    }
    return commands.joined(separator: " && ")
  }

  private static func validateLocalPath(
    _ path: String,
    allowMissingLeaf: Bool
  ) throws {
    let standardized = (path as NSString).standardizingPath
    guard !path.isEmpty,
          path.hasPrefix("/"),
          standardized == path,
          path.rangeOfCharacter(from: .controlCharacters) == nil,
          !isProtectedPath(standardized) else {
      throw NSError(domain: "FirFileManager", code: 3, userInfo: [NSLocalizedDescriptionKey: "Geçersiz veya korunan yol."])
    }
    var url = URL(fileURLWithPath: path)
    if allowMissingLeaf && !FileManager.default.fileExists(atPath: path) {
      url.deleteLastPathComponent()
    }
    let values = try url.resourceValues(forKeys: [.volumeIsLocalKey])
    if values.volumeIsLocal == false {
      throw NSError(domain: "FirFileManager", code: 4, userInfo: [NSLocalizedDescriptionKey: "Ağ birimlerinde yerel yönetici yetkisi kullanılamaz."])
    }
  }

  private static func isProtectedPath(_ path: String) -> Bool {
    let home = (NSHomeDirectory() as NSString).standardizingPath
    return path == "/" || path == home || path.hasPrefix(home + "/")
  }

  /// Reject links and unbounded trees before invoking the fixed native command.
  /// Dart owns hashing and post-copy verification; native elevation only copies
  /// a regular local tree and never follows a link into another location.
  private static func validateSafeCopyTree(_ path: String) throws {
    let fileManager = FileManager.default
    let rootURL = URL(fileURLWithPath: path)
    let keys: Set<URLResourceKey> = [.isDirectoryKey, .isSymbolicLinkKey]
    let rootValues = try rootURL.resourceValues(forKeys: keys)
    if rootValues.isSymbolicLink == true {
      throw NSError(domain: "FirFileManager", code: 5, userInfo: [NSLocalizedDescriptionKey: "Bağlantı içeren yol için yönetici işlemi reddedildi."])
    }
    guard rootValues.isDirectory == true else { return }
    var count = 0
    var enumerationError: Error?
    guard let enumerator = fileManager.enumerator(
      at: rootURL,
      includingPropertiesForKeys: Array(keys),
      options: [],
      errorHandler: { _, error in
        enumerationError = error
        return false
      }
    ) else {
      throw NSError(domain: "FirFileManager", code: 6, userInfo: [NSLocalizedDescriptionKey: "Klasör içeriği okunamadı."])
    }
    for case let childURL as URL in enumerator {
      count += 1
      if count > 100_000 || enumerator.level > 64 {
        throw NSError(domain: "FirFileManager", code: 7, userInfo: [NSLocalizedDescriptionKey: "Yönetici işlemi için klasör sınırı aşıldı."])
      }
      if try childURL.resourceValues(forKeys: keys).isSymbolicLink == true {
        throw NSError(domain: "FirFileManager", code: 8, userInfo: [NSLocalizedDescriptionKey: "Bağlantı içeren yol için yönetici işlemi reddedildi."])
      }
    }
    if let enumerationError { throw enumerationError }
  }

  private static func validateSafeAncestors(of path: String) throws {
    let fileManager = FileManager.default
    var url = URL(fileURLWithPath: path)
    if !fileManager.fileExists(atPath: path) {
      url.deleteLastPathComponent()
    }
    while url.path != "/" {
      if try url.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink == true {
        throw NSError(domain: "FirFileManager", code: 9, userInfo: [NSLocalizedDescriptionKey: "Bağlantı üzerinden hedef yol kullanılamaz."])
      }
      url.deleteLastPathComponent()
    }
  }

  private static func allocatedTreeSize(path: String) throws -> Int64 {
    let fileManager = FileManager.default
    let url = URL(fileURLWithPath: path)
    let keys: Set<URLResourceKey> = [
      .isDirectoryKey,
      .isRegularFileKey,
      .isSymbolicLinkKey,
      .fileAllocatedSizeKey,
      .totalFileAllocatedSizeKey,
    ]

    func allocatedSize(of itemURL: URL) throws -> Int64 {
      let values = try itemURL.resourceValues(forKeys: keys)
      if values.isSymbolicLink == true || values.isDirectory == true {
        return 0
      }
      guard values.isRegularFile == true else { return 0 }
      return Int64(values.totalFileAllocatedSize ?? values.fileAllocatedSize ?? 0)
    }

    let rootValues = try url.resourceValues(forKeys: keys)
    if rootValues.isDirectory != true {
      return try allocatedSize(of: url)
    }

    var enumerationError: Error?
    guard let enumerator = fileManager.enumerator(
      at: url,
      includingPropertiesForKeys: Array(keys),
      options: [],
      errorHandler: { _, error in
        enumerationError = error
        return false
      }
    ) else {
      throw NSError(domain: "FirFileManager", code: 5, userInfo: [NSLocalizedDescriptionKey: "Klasör içeriği okunamadı."])
    }
    var total: Int64 = 0
    for case let childURL as URL in enumerator {
      total += try allocatedSize(of: childURL)
    }
    if let enumerationError {
      throw enumerationError
    }
    return total
  }
}
