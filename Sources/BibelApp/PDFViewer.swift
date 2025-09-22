#if canImport(SwiftUI)
import SwiftUI
#if canImport(PDFKit)
import PDFKit
#endif

struct PDFViewer: View {
    let url: URL
    #if !canImport(PDFKit)
    @Environment(\.openURL) private var openURL: OpenURLAction
    #endif

    var body: some View {
        #if canImport(PDFKit)
        PDFKitView(url: url)
            .ignoresSafeArea()
        #else
        VStack(spacing: 12) {
            Text("PDF-Vorschau auf diesem Gerät nicht verfügbar.")
                .multilineTextAlignment(.center)
            Button("PDF öffnen") { openURL(url) }
        }
        .padding()
        #endif
    }
}

#if canImport(PDFKit)
struct PDFKitView: UIViewRepresentable {
    let url: URL

    func makeUIView(context: Context) -> PDFView {
        let pdfView = PDFView()
        pdfView.document = PDFDocument(url: url)
        pdfView.autoScales = true
        return pdfView
    }

    func updateUIView(_ uiView: PDFView, context: Context) {}
}
#endif
#endif
