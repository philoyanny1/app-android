#if canImport(SwiftUI)
import SwiftUI
#if canImport(PDFKit)
import PDFKit
#endif

struct CustomPDFKitView: View {
    let url: URL
    @Environment(\.openURL) private var openURL: OpenURLAction

    var body: some View {
        #if canImport(PDFKit)
        CustomPDFViewer(url: url)
            .ignoresSafeArea()
        #else
        VStack(spacing: 12) {
            Text("PDF-Vorschau auf diesem Gerät nicht verfügbar.")
                .multilineTextAlignment(.center)
            Button("PDF öffnen") {
                openURL(url)
            }
        }
        .padding()
        #endif
    }
}

#if canImport(PDFKit) && canImport(UIKit)
struct CustomPDFViewer: UIViewRepresentable {
    let url: URL

    func makeUIView(context: Context) -> PDFView {
        let pdfView = PDFView()
        pdfView.autoScales = true
        pdfView.document = PDFDocument(url: url)
        return pdfView
    }

    func updateUIView(_ uiView: PDFView, context: Context) {}
}
#endif
#endif
