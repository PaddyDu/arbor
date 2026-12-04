import AppKit
import UniformTypeIdentifiers

/// One entry in Explorer's "New ▸" menu: built-in types, installed-app documents, or user templates.
struct NewItemTemplate: Hashable {
    enum Source: Hashable {
        case emptyText
        case rtf
        case markdown
        case shellScript
        case emptyZip
        case officeDocx
        case officeXlsx
        case officePptx
        case odfText
        case odfSpreadsheet
        case odfPresentation
        case userFile(URL)
    }

    let id: String
    let title: String
    let defaultBaseName: String
    let fileExtension: String
    let source: Source
    let appBundleID: String?
}

/// Discovers "New ▸" document types strictly from installed macOS apps and the user's Templates folder,
/// recreating Windows Explorer's ShellNew menu without showing entries for apps that aren't installed.
enum NewItemTemplates {
    /// User-customizable templates folder: drop any file here to add it to "New ▸".
    static var templatesFolderURL: URL {
        FileManager.default.realHomeDirectory
            .appendingPathComponent("Library/Application Support/Arbor/Templates", isDirectory: true)
    }

    static func availableTemplates(
        isAppInstalled: (String) -> Bool = defaultIsAppInstalled
    ) -> [NewItemTemplate] {
        var result: [NewItemTemplate] = []

        // Microsoft Office — each entry appears only when that exact Microsoft app is installed.
        let hasWord = isAppInstalled("com.microsoft.Word")
        let hasExcel = isAppInstalled("com.microsoft.Excel")
        let hasPowerPoint = isAppInstalled("com.microsoft.Powerpoint")

        if hasWord {
            result.append(NewItemTemplate(
                id: "docx",
                title: String(localized: "Microsoft Word Document"),
                defaultBaseName: String(localized: "New Microsoft Word Document"),
                fileExtension: "docx",
                source: .officeDocx,
                appBundleID: "com.microsoft.Word"
            ))
        }
        if hasExcel {
            result.append(NewItemTemplate(
                id: "xlsx",
                title: String(localized: "Microsoft Excel Worksheet"),
                defaultBaseName: String(localized: "New Microsoft Excel Worksheet"),
                fileExtension: "xlsx",
                source: .officeXlsx,
                appBundleID: "com.microsoft.Excel"
            ))
        }
        if hasPowerPoint {
            result.append(NewItemTemplate(
                id: "pptx",
                title: String(localized: "Microsoft PowerPoint Presentation"),
                defaultBaseName: String(localized: "New Microsoft PowerPoint Presentation"),
                fileExtension: "pptx",
                source: .officePptx,
                appBundleID: "com.microsoft.Powerpoint"
            ))
        }

        // WPS Office — shown only when installed (for formats not already covered by Microsoft Office).
        if isAppInstalled("com.kingsoft.wpsoffice.mac") {
            if !hasWord {
                result.append(NewItemTemplate(
                    id: "wps-docx",
                    title: String(localized: "WPS Writer Document"),
                    defaultBaseName: String(localized: "New Document"),
                    fileExtension: "docx",
                    source: .officeDocx,
                    appBundleID: "com.kingsoft.wpsoffice.mac"
                ))
            }
            if !hasExcel {
                result.append(NewItemTemplate(
                    id: "wps-xlsx",
                    title: String(localized: "WPS Spreadsheets"),
                    defaultBaseName: String(localized: "New Worksheet"),
                    fileExtension: "xlsx",
                    source: .officeXlsx,
                    appBundleID: "com.kingsoft.wpsoffice.mac"
                ))
            }
            if !hasPowerPoint {
                result.append(NewItemTemplate(
                    id: "wps-pptx",
                    title: String(localized: "WPS Presentation"),
                    defaultBaseName: String(localized: "New Presentation"),
                    fileExtension: "pptx",
                    source: .officePptx,
                    appBundleID: "com.kingsoft.wpsoffice.mac"
                ))
            }
        }

        // LibreOffice — OpenDocument formats shown only when LibreOffice is installed.
        if isAppInstalled("org.libreoffice.script") {
            result.append(NewItemTemplate(
                id: "odt",
                title: String(localized: "OpenDocument Text"),
                defaultBaseName: String(localized: "New OpenDocument Text"),
                fileExtension: "odt",
                source: .odfText,
                appBundleID: "org.libreoffice.script"
            ))
            result.append(NewItemTemplate(
                id: "ods",
                title: String(localized: "OpenDocument Spreadsheet"),
                defaultBaseName: String(localized: "New OpenDocument Spreadsheet"),
                fileExtension: "ods",
                source: .odfSpreadsheet,
                appBundleID: "org.libreoffice.script"
            ))
            result.append(NewItemTemplate(
                id: "odp",
                title: String(localized: "OpenDocument Presentation"),
                defaultBaseName: String(localized: "New OpenDocument Presentation"),
                fileExtension: "odp",
                source: .odfPresentation,
                appBundleID: "org.libreoffice.script"
            ))
        }

        // Built-in plain-text, script, Markdown, RTF, and ZIP formats are always available.
        result.append(NewItemTemplate(
            id: "txt",
            title: String(localized: "Text Document"),
            defaultBaseName: String(localized: "New Text Document"),
            fileExtension: "txt",
            source: .emptyText,
            appBundleID: nil
        ))
        result.append(NewItemTemplate(
            id: "md",
            title: String(localized: "Markdown Document"),
            defaultBaseName: String(localized: "New Markdown Document"),
            fileExtension: "md",
            source: .markdown,
            appBundleID: nil
        ))
        result.append(NewItemTemplate(
            id: "rtf",
            title: String(localized: "Rich Text Document"),
            defaultBaseName: String(localized: "New Rich Text Document"),
            fileExtension: "rtf",
            source: .rtf,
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
        result.append(NewItemTemplate(
            id: "zip",
            title: String(localized: "Compressed (zipped) Folder"),
            defaultBaseName: String(localized: "New Compressed Folder"),
            fileExtension: "zip",
            source: .emptyZip,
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

    static func defaultIsAppInstalled(_ bundleID: String) -> Bool {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) != nil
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
            var st = stat()
            return lstat(folder.appendingPathComponent($0).path, &st) == 0
        }
        let destination = folder.appendingPathComponent(name)

        switch template.source {
        case .emptyText:
            try Data().write(to: destination, options: .withoutOverwriting)
        case .rtf:
            let rtf = "{\\rtf1\\ansi\\deff0{\\fonttbl{\\f0 Helvetica;}}\\f0\\fs24 }"
            try Data(rtf.utf8).write(to: destination, options: .withoutOverwriting)
        case .markdown:
            try Data("# \(template.defaultBaseName)\n\n".utf8).write(to: destination, options: .withoutOverwriting)
        case .shellScript:
            try Data("#!/bin/zsh\n\n".utf8).write(to: destination, options: .withoutOverwriting)
            try? fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: destination.path)
        case .emptyZip:
            // Valid empty ZIP archive (End of Central Directory record: PK\x05\x06 + 18 zero bytes).
            let emptyZip = Data([0x50, 0x4B, 0x05, 0x06] + Array(repeating: UInt8(0), count: 18))
            try emptyZip.write(to: destination, options: .withoutOverwriting)
        case .officeDocx:
            try writeZipPackage(entries: minimalDocxEntries, to: destination)
        case .officeXlsx:
            try writeZipPackage(entries: minimalXlsxEntries, to: destination)
        case .officePptx:
            try writeZipPackage(entries: minimalPptxEntries, to: destination)
        case .odfText:
            try writeZipPackage(entries: minimalOdfEntries(mime: "application/vnd.oasis.opendocument.text", bodyTag: "office:text"), to: destination, isOdf: true)
        case .odfSpreadsheet:
            try writeZipPackage(entries: minimalOdfEntries(mime: "application/vnd.oasis.opendocument.spreadsheet", bodyTag: "office:spreadsheet"), to: destination, isOdf: true)
        case .odfPresentation:
            try writeZipPackage(entries: minimalOdfEntries(mime: "application/vnd.oasis.opendocument.presentation", bodyTag: "office:presentation"), to: destination, isOdf: true)
        case .userFile(let source):
            try fm.copyItem(at: source, to: destination)
        }
        return destination
    }

    private static func writeZipPackage(entries: [(String, String)], to destination: URL, isOdf: Bool = false) throws {
        let fm = FileManager.default
        let staging = fm.temporaryDirectory.appendingPathComponent("arbor-doc-\(UUID().uuidString)", isDirectory: true)
        defer { try? fm.removeItem(at: staging) }
        for (relPath, xml) in entries {
            let fileURL = staging.appendingPathComponent(relPath)
            try fm.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(xml.utf8).write(to: fileURL)
        }
        let tempZip = staging.appendingPathComponent(".out.zip")
        func runZip(_ args: [String]) throws {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/zip")
            process.currentDirectoryURL = staging
            process.arguments = args
            process.standardInput = FileHandle.nullDevice
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            try process.run()
            process.waitUntilExit()
            if process.terminationStatus != 0 {
                throw CocoaError(.fileWriteUnknown)
            }
        }
        if isOdf {
            // OASIS ODF 1.2 §3.3 requires `mimetype` first, stored uncompressed without extra fields.
            try runZip(["-q", "-0", "-X", tempZip.path, "mimetype"])
            let rest = entries.map(\.0).filter { $0 != "mimetype" }
            if !rest.isEmpty {
                try runZip(["-q", "-X", "-u", tempZip.path] + rest)
            }
        } else {
            try runZip(["-q", "-r", tempZip.path, "."])
        }
        try fm.moveItem(at: tempZip, to: destination)
    }

    private static func minimalOdfEntries(mime: String, bodyTag: String) -> [(String, String)] {
        let manifest = """
        <?xml version="1.0" encoding="UTF-8"?>
        <manifest:manifest xmlns:manifest="urn:oasis:names:tc:opendocument:xmlns:manifest:1.0" manifest:version="1.2">
          <manifest:file-entry manifest:full-path="/" manifest:media-type="\(mime)"/>
          <manifest:file-entry manifest:full-path="content.xml" manifest:media-type="text/xml"/>
        </manifest:manifest>
        """
        let content = """
        <?xml version="1.0" encoding="UTF-8"?>
        <office:document-content xmlns:office="urn:oasis:names:tc:opendocument:xmlns:office:1.0" office:version="1.2">
          <office:body><\(bodyTag)/></office:body>
        </office:document-content>
        """
        return [
            ("mimetype", mime),
            ("META-INF/manifest.xml", manifest),
            ("content.xml", content),
        ]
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
