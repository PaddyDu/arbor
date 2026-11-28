import AppKit
import UniformTypeIdentifiers

/// One entry in Explorer's "New ▸" menu: built-in types, installed-app documents, or user templates.
struct NewItemTemplate: Hashable {
    enum Source: Hashable {
        case emptyText
        case rtf
        case markdown
        case emptyZip
        case shellScript
        case officeDocx
        case officeXlsx
        case officePptx
        case userFile(URL)
    }

    let id: String
    let title: String
    let defaultBaseName: String
    let fileExtension: String
    let source: Source
    let appBundleID: String?
}

/// Discovers "New ▸" document types based on installed macOS apps and the user's Templates folder,
/// recreating Windows Explorer's ShellNew menu.
enum NewItemTemplates {
    /// User-customizable templates folder: drop any file here to add it to "New ▸".
    static var templatesFolderURL: URL {
        FileManager.default.realHomeDirectory
            .appendingPathComponent("Library/Application Support/Arbor/Templates", isDirectory: true)
    }

    static func availableTemplates() -> [NewItemTemplate] {
        var result: [NewItemTemplate] = [
            NewItemTemplate(
                id: "txt",
                title: String(localized: "Text Document"),
                defaultBaseName: String(localized: "New Text Document"),
                fileExtension: "txt",
                source: .emptyText,
                appBundleID: nil
            ),
            NewItemTemplate(
                id: "rtf",
                title: String(localized: "Rich Text Document"),
                defaultBaseName: String(localized: "New Rich Text Document"),
                fileExtension: "rtf",
                source: .rtf,
                appBundleID: nil
            ),
            NewItemTemplate(
                id: "md",
                title: String(localized: "Markdown Document"),
                defaultBaseName: String(localized: "New Markdown Document"),
                fileExtension: "md",
                source: .markdown,
                appBundleID: nil
            ),
        ]

        // Office / Productivity apps: show when Word/Pages/LibreOffice, Excel/Numbers, PowerPoint/Keynote are installed.
        if let app = installedApp(bundleIDs: ["com.microsoft.Word", "com.apple.iWork.Pages", "org.libreoffice.script"]) {
            result.append(NewItemTemplate(
                id: "docx",
                title: String(localized: "Word Document (.docx)"),
                defaultBaseName: String(localized: "New Document"),
                fileExtension: "docx",
                source: .officeDocx,
                appBundleID: app
            ))
        }
        if let app = installedApp(bundleIDs: ["com.microsoft.Excel", "com.apple.iWork.Numbers", "org.libreoffice.script"]) {
            result.append(NewItemTemplate(
                id: "xlsx",
                title: String(localized: "Excel Worksheet (.xlsx)"),
                defaultBaseName: String(localized: "New Worksheet"),
                fileExtension: "xlsx",
                source: .officeXlsx,
                appBundleID: app
            ))
        }
        if let app = installedApp(bundleIDs: ["com.microsoft.Powerpoint", "com.apple.iWork.Keynote", "org.libreoffice.script"]) {
            result.append(NewItemTemplate(
                id: "pptx",
                title: String(localized: "PowerPoint Presentation (.pptx)"),
                defaultBaseName: String(localized: "New Presentation"),
                fileExtension: "pptx",
                source: .officePptx,
                appBundleID: app
            ))
        }

        result.append(NewItemTemplate(
            id: "zip",
            title: String(localized: "Compressed (zipped) Folder"),
            defaultBaseName: String(localized: "New Compressed Folder"),
            fileExtension: "zip",
            source: .emptyZip,
            appBundleID: nil
        ))
        result.append(NewItemTemplate(
            id: "sh",
            title: String(localized: "Shell Script (.sh)"),
            defaultBaseName: String(localized: "New Script"),
            fileExtension: "sh",
            source: .shellScript,
            appBundleID: nil
        ))

        // User templates from ~/Library/Application Support/Arbor/Templates
        let fm = FileManager.default
        if let files = try? fm.contentsOfDirectory(at: templatesFolderURL, includingPropertiesForKeys: [.isRegularFileKey], options: [.skipsHiddenFiles]) {
            for file in files.sorted(by: { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }) {
                guard (try? file.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true else { continue }
                let ext = file.pathExtension
                let base = file.deletingPathExtension().lastPathComponent
                result.append(NewItemTemplate(
                    id: "user:\(file.pathKey)",
                    title: base,
                    defaultBaseName: base,
                    fileExtension: ext,
                    source: .userFile(file),
                    appBundleID: nil
                ))
            }
        }
        return result
    }

    static func icon(for template: NewItemTemplate) -> NSImage {
        if case .userFile(let url) = template.source {
            return IconCache.icon(for: url).menuSized
        }
        if let bundleID = template.appBundleID,
           let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            return NSWorkspace.shared.icon(forFile: appURL.path).menuSized
        }
        if let type = UTType(filenameExtension: template.fileExtension) {
            return NSWorkspace.shared.icon(for: type).menuSized
        }
        return NSWorkspace.shared.icon(for: .data).menuSized
    }

    /// Creates a new file from `template` in `folder` and returns its URL.
    static func create(_ template: NewItemTemplate, in folder: URL) throws -> URL {
        let fm = FileManager.default
        let ext: String? = template.fileExtension.isEmpty ? nil : template.fileExtension
        let name = NameGenerator.uniqueName(base: template.defaultBaseName, ext: ext) {
            fm.fileExists(atPath: folder.appendingPathComponent($0).path)
        }
        let destination = folder.appendingPathComponent(name)

        switch template.source {
        case .emptyText:
            try Data().write(to: destination)
        case .rtf:
            let rtf = "{\\rtf1\\ansi\\deff0{\\fonttbl{\\f0 Helvetica;}}\\f0\\fs24 }"
            try Data(rtf.utf8).write(to: destination)
        case .markdown:
            try Data("# \(template.defaultBaseName)\n\n".utf8).write(to: destination)
        case .emptyZip:
            // Valid empty ZIP archive (End of Central Directory record: PK\x05\x06 + 18 zero bytes).
            let emptyZip = Data([0x50, 0x4B, 0x05, 0x06] + Array(repeating: UInt8(0), count: 18))
            try emptyZip.write(to: destination)
        case .shellScript:
            try Data("#!/bin/zsh\n\n".utf8).write(to: destination)
            try? fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: destination.path)
        case .officeDocx:
            try writeMinimalOOXML(entries: minimalDocxEntries, to: destination)
        case .officeXlsx:
            try writeMinimalOOXML(entries: minimalXlsxEntries, to: destination)
        case .officePptx:
            try writeMinimalOOXML(entries: minimalPptxEntries, to: destination)
        case .userFile(let source):
            try fm.copyItem(at: source, to: destination)
        }
        return destination
    }

    private static func installedApp(bundleIDs: [String]) -> String? {
        bundleIDs.first { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) != nil }
    }

    private static func writeMinimalOOXML(entries: [(String, String)], to destination: URL) throws {
        let fm = FileManager.default
        let staging = fm.temporaryDirectory.appendingPathComponent("arbor-ooxml-\(UUID().uuidString)", isDirectory: true)
        defer { try? fm.removeItem(at: staging) }
        for (relPath, xml) in entries {
            let fileURL = staging.appendingPathComponent(relPath)
            try fm.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(xml.utf8).write(to: fileURL)
        }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/zip")
        process.currentDirectoryURL = staging
        process.arguments = ["-q", "-r", destination.path, "."]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        if process.terminationStatus != 0 {
            throw CocoaError(.fileWriteUnknown)
        }
    }

    private static let minimalDocxEntries: [(String, String)] = [
        ("[Content_Types].xml",
         #"<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/></Types>"#),
        ("_rels/.rels",
         #"<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/></Relationships>"#),
        ("word/document.xml",
         #"<?xml version="1.0" encoding="UTF-8" standalone="yes"?><w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:body><w:p/></w:body></w:document>"#),
    ]

    private static let minimalXlsxEntries: [(String, String)] = [
        ("[Content_Types].xml",
         #"<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/><Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/></Types>"#),
        ("_rels/.rels",
         #"<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/></Relationships>"#),
        ("xl/workbook.xml",
         #"<?xml version="1.0" encoding="UTF-8" standalone="yes"?><workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheets><sheet name="Sheet1" sheetId="1" r:id="rId1"/></sheets></workbook>"#),
        ("xl/_rels/workbook.xml.rels",
         #"<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/></Relationships>"#),
        ("xl/worksheets/sheet1.xml",
         #"<?xml version="1.0" encoding="UTF-8" standalone="yes"?><worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetData/></worksheet>"#),
    ]

    private static let minimalPptxEntries: [(String, String)] = [
        ("[Content_Types].xml",
         #"<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/ppt/presentation.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.presentation.main+xml"/><Override PartName="/ppt/slides/slide1.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.slide+xml"/></Types>"#),
        ("_rels/.rels",
         #"<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="ppt/presentation.xml"/></Relationships>"#),
        ("ppt/presentation.xml",
         #"<?xml version="1.0" encoding="UTF-8" standalone="yes"?><p:presentation xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><p:sldIdLst><p:sldId id="256" r:id="rId1"/></p:sldIdLst></p:presentation>"#),
        ("ppt/_rels/presentation.xml.rels",
         #"<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slide" Target="slides/slide1.xml"/></Relationships>"#),
        ("ppt/slides/slide1.xml",
         #"<?xml version="1.0" encoding="UTF-8" standalone="yes"?><p:sld xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main"><p:cSld><p:spTree/></p:cSld></p:sld>"#),
    ]
}
