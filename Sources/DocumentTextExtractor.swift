import Foundation
import PDFKit
import UIKit

enum DocumentTextExtractor {
    static func extractText(from url: URL) -> String {
        let accessed = url.startAccessingSecurityScopedResource()
        defer {
            if accessed { url.stopAccessingSecurityScopedResource() }
        }

        let ext = url.pathExtension.lowercased()
        switch ext {
        case "pdf":
            if let doc = PDFDocument(url: url) {
                var out = ""
                for i in 0..<doc.pageCount {
                    if let pageText = doc.page(at: i)?.string {
                        out += pageText + "\n"
                    }
                }
                return out.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            return ""
        case "html", "htm":
            if let data = try? Data(contentsOf: url),
               let attr = try? NSAttributedString(
                   data: data,
                   options: [.documentType: NSAttributedString.DocumentType.html,
                             .characterEncoding: String.Encoding.utf8.rawValue],
                   documentAttributes: nil
               ) {
                return attr.string
            }
            return (try? String(contentsOf: url, encoding: .utf8)) ?? ""
        case "rtf":
            if let data = try? Data(contentsOf: url),
               let attr = try? NSAttributedString(
                   data: data,
                   options: [.documentType: NSAttributedString.DocumentType.rtf],
                   documentAttributes: nil
               ) {
                return attr.string
            }
            return ""
        default:
            if let utf8 = try? String(contentsOf: url, encoding: .utf8) {
                return utf8
            }
            if let data = try? Data(contentsOf: url),
               let eucKr = String(data: data, encoding: String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(CFStringEncodings.EUC_KR.rawValue)))) {
                return eucKr
            }
            return ""
        }
    }
}
