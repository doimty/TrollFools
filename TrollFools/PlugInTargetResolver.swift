//
//  PlugInTargetResolver.swift
//  TrollFools
//

import ArArchiveKit
import CocoaLumberjackSwift
import Foundation
import OrderedCollections
import SWCompression
import ZIPFoundation

struct PlugInTargets {
    let bundleIDs: [String]
    let executables: [String]
}

enum PlugInTargetResolver {
    private static let filterDirectories = [
        "Library/MobileSubstrate/DynamicLibraries/",
        "usr/lib/TweakInject/",
        "Library/TweakInject/",
    ]

    static func resolve(_ url: URL, completion: @escaping (PlugInTargets) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            let targets: PlugInTargets
            do {
                targets = try readTargets(at: url)
            } catch {
                DDLogWarn("Unable to resolve plug-in targets for \(url.lastPathComponent): \(error)", ddlog: InjectorV3.main.logger)
                targets = PlugInTargets(bundleIDs: [], executables: [])
            }
            DispatchQueue.main.async {
                completion(targets)
            }
        }
    }

    private static func readTargets(at url: URL) throws -> PlugInTargets {
        var bundleIDs = OrderedSet<String>()
        var executables = OrderedSet<String>()

        func readFilter(_ data: Data) throws {
            guard let plist = try PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any],
                  let filter = plist["Filter"] as? [String: Any]
            else { return }

            if let bundles = filter["Bundles"] as? [String] {
                bundleIDs.formUnion(bundles)
            }
            if let names = filter["Executables"] as? [String] {
                executables.formUnion(names)
            }
        }

        switch url.pathExtension.lowercased() {
        case "deb":
            try readDebianFilters(at: url, readFilter)
        case "zip":
            try readZipFilters(at: url, readFilter)
        case "dylib":
            let plistURL = url.deletingPathExtension().appendingPathExtension("plist")
            try readFilter(Data(contentsOf: plistURL))
        default:
            break
        }
        return PlugInTargets(bundleIDs: Array(bundleIDs), executables: Array(executables))
    }

    private static func normalizedPath(_ name: String) -> String? {
        let components = name.split(separator: "/").filter { $0 != "." }
        guard !components.contains(".."), !components.contains("__MACOSX") else { return nil }
        return components.joined(separator: "/")
    }

    private static func debianArchive(at url: URL) throws -> ArArchiveReader {
        let data = try Data(contentsOf: url, options: .mappedIfSafe)
        return try ArArchiveReader(archive: [UInt8](data))
    }

    private static func readDebianFilters(at url: URL, _ readFilter: (Data) throws -> Void) throws {
        let tarURL = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).tar")
        defer { try? FileManager.default.removeItem(at: tarURL) }
        try InjectorV3.main.debianTarData(from: debianArchive(at: url)).write(to: tarURL)

        let handle = try FileHandle(forReadingFrom: tarURL)
        defer { try? handle.close() }
        var reader = TarReader(fileHandle: handle)
        while let entry = try reader.read() {
            guard entry.info.type == .regular, entry.info.name.lowercased().hasSuffix(".plist"),
                  let path = normalizedPath(entry.info.name),
                  filterDirectories.contains(where: { path.hasPrefix($0) || path.hasPrefix("var/jb/" + $0) }),
                  let data = entry.data
            else { continue }
            try readFilter(data)
        }
    }

    private static func readZipFilters(at url: URL, _ readFilter: (Data) throws -> Void) throws {
        let archive = try ZIPFoundation.Archive(url: url, accessMode: .read)
        var dylibs = Set<String>()
        var plists = [(path: String, entry: ZIPFoundation.Entry)]()
        for entry in archive where entry.type == .file {
            let name = entry.path
            guard let path = normalizedPath(name.isEmpty ? entry.path(using: .utf8) : name) else { continue }
            let file = path as NSString
            switch file.pathExtension.lowercased() {
            case "dylib":
                dylibs.insert(file.deletingPathExtension)
            case "plist":
                plists.append((path, entry))
            default:
                continue
            }
        }

        for (path, entry) in plists {
            guard dylibs.contains((path as NSString).deletingPathExtension) ||
                filterDirectories.contains(where: { ("/" + path).contains("/" + $0) })
            else { continue }

            var data = Data()
            let checksum = try archive.extract(entry) { data.append($0) }
            guard checksum == entry.checksum else { throw ZIPFoundation.Archive.ArchiveError.invalidCRC32 }
            try readFilter(data)
        }
    }
}
