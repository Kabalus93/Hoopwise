// Reads a source PDF for the library audit (macOS PDFKit, no installs).
//   swift tools/library/scripts/pdfpages.swift text  <file.pdf> <outdir>         → page-001.txt …
//   swift tools/library/scripts/pdfpages.swift image <file.pdf> <outdir> <pages> → page-012.png (pages "12,13" or "10-14")
// Page numbers are the PDF's own (1-based), which may differ from the printed ones.
import Foundation
import PDFKit
import AppKit

let args = CommandLine.arguments
guard args.count >= 4, let doc = PDFDocument(url: URL(fileURLWithPath: args[2])) else {
    print("usage: text|image <file.pdf> <outdir> [pages]"); exit(1)
}
let out = URL(fileURLWithPath: args[3], isDirectory: true)
try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

func pages(_ spec: String) -> [Int] {
    spec.split(separator: ",").flatMap { part -> [Int] in
        let r = part.split(separator: "-").compactMap { Int($0) }
        return r.count == 2 ? Array(r[0]...r[1]) : r
    }
}

switch args[1] {
case "text":
    for i in 0..<doc.pageCount {
        let text = doc.page(at: i)?.string ?? ""
        try? text.write(to: out.appendingPathComponent(String(format: "page-%03d.txt", i + 1)), atomically: true, encoding: .utf8)
    }
    print("\(doc.pageCount) pages → \(out.path)")
case "image":
    for n in pages(args.count > 4 ? args[4] : "1") where n >= 1 && n <= doc.pageCount {
        guard let page = doc.page(at: n - 1) else { continue }
        let bounds = page.bounds(for: .mediaBox)
        let scale: CGFloat = 2
        let size = NSSize(width: bounds.width * scale, height: bounds.height * scale)
        let image = page.thumbnail(of: size, for: .mediaBox)
        guard let tiff = image.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff),
              let png = rep.representation(using: .png, properties: [:]) else { continue }
        try? png.write(to: out.appendingPathComponent(String(format: "page-%03d.png", n)))
    }
    print("rendered → \(out.path)")
default:
    print("text or image"); exit(1)
}
