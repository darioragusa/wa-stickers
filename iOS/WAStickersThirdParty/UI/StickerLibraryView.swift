import SwiftUI

struct StickerLibraryView: View {
    @State private var packs: [StickerPack] = []
    @State private var navigationPath: [String] = []
    @State private var showingCreate = false
    @State private var createAnimated = false
    @State private var showingDatabaseImporter = false
    @State private var showingImportConfirmation = false
    @State private var showingDeleteConfirmation = false
    @State private var packToDelete: StickerPack?
    @State private var exportURL: URL?
    @State private var showingExport = false
    @State private var errorMessage: String?
    @State private var isBusy = false

    var body: some View {
        NavigationStack(path: $navigationPath) {
            ZStack {
                Color(uiColor: .systemGroupedBackground).ignoresSafeArea()
                if packs.isEmpty {
                    ContentUnavailableView {
                        Label("La tua libreria è vuota", systemImage: "face.smiling")
                    } description: {
                        Text("Crea un pacchetto e aggiungi i tuoi sticker.")
                    } actions: {
                        Button("Crea pacchetto") { createPack(animated: false) }
                            .buttonStyle(.borderedProminent)
                    }
                } else {
                    List {
                        ForEach(packs, id: \.identifier) { pack in
                            HStack(spacing: 12) {
                                NavigationLink(value: pack.identifier) {
                                    PackRow(pack: pack)
                                }
                                Button {
                                    send(pack)
                                } label: {
                                    Image(systemName: "plus.circle.fill")
                                        .font(.title2)
                                        .foregroundStyle(.blue)
                                }
                                .buttonStyle(.plain)
                                .disabled(!canAdd(pack))
                                .accessibilityLabel("Aggiungi \(pack.name) a WhatsApp")
                            }
                            .listRowBackground(Color(uiColor: .secondarySystemGroupedBackground))
                            .swipeActions(allowsFullSwipe: false) {
                                Button(role: .destructive) {
                                    packToDelete = pack
                                    showingDeleteConfirmation = true
                                } label: {
                                    Label("Elimina", systemImage: "trash")
                                }
                            }
                        }
                    }
                    .scrollContentBackground(.hidden)
                    .listStyle(.insetGrouped)
                }
                if isBusy { ProgressView("Operazione in corso…").padding().background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14)) }
            }
            .navigationTitle("I miei sticker")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button { createPack(animated: false) } label: { Label("Nuovo pacchetto statico", systemImage: "plus") }
                        Button { createPack(animated: true) } label: { Label("Nuovo pacchetto animato", systemImage: "play.rectangle") }
                        Divider()
                        Button { exportDatabase() } label: { Label("Esporta database", systemImage: "square.and.arrow.up") }
                        Button { showingImportConfirmation = true } label: { Label("Importa database", systemImage: "square.and.arrow.down") }
                    } label: {
                        Image(systemName: "plus")
                            .font(.headline.weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(width: 34, height: 34)
                            .background(Color.blue, in: Circle())
                    }
                    .accessibilityLabel("Azioni libreria")
                }
            }
            .navigationDestination(for: String.self) { identifier in
                if let pack = packs.first(where: { $0.identifier == identifier }) {
                    StickerPackDetailView(pack: pack) { reloadPacks() }
                } else {
                    ContentUnavailableView("Pacchetto non trovato", systemImage: "questionmark.folder")
                }
            }
        }
        .task { reloadPacks() }
        .sheet(isPresented: $showingCreate) {
            CreatePackView(animated: createAnimated, onCreate: { name, publisher in
                do {
                    let pack = try Self.makePack(name: name, publisher: publisher, animated: createAnimated)
                    try StickerLibrary.shared.save(pack)
                    reloadPacks()
                    showingCreate = false
                    navigationPath.append(pack.identifier)
                } catch { errorMessage = error.localizedDescription }
            }, onCancel: { showingCreate = false })
            .presentationDetents([.medium])
            .presentationDragIndicator(.visible)
        }
        .fileImporter(isPresented: $showingDatabaseImporter, allowedContentTypes: [.data], allowsMultipleSelection: false) { result in
            do {
                guard let url = try result.get().first else { return }
                try StickerLibrary.shared.importDatabase(from: url)
                reloadPacks()
            } catch { errorMessage = error.localizedDescription }
        }
        .confirmationDialog("Sostituire la libreria?", isPresented: $showingImportConfirmation, titleVisibility: .visible) {
            Button("Importa database", role: .destructive) { showingDatabaseImporter = true }
            Button("Annulla", role: .cancel) { }
        } message: {
            Text("Il database importato sostituirà i pacchetti attuali. Esporta prima un backup se vuoi conservarli.")
        }
        .alert("Eliminare il pacchetto?", isPresented: $showingDeleteConfirmation, presenting: packToDelete) { pack in
            Button("Elimina", role: .destructive) { delete(pack); packToDelete = nil }
            Button("Annulla", role: .cancel) { packToDelete = nil }
        } message: { pack in
            Text("Il pacchetto \"\(pack.name)\" e tutti i suoi sticker verranno eliminati dalla libreria.")
        }
        .sheet(isPresented: $showingExport, onDismiss: cleanupExport) {
            if let exportURL {
                ActivitySheet(items: [exportURL])
            }
        }
        .alert("Attenzione", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("OK", role: .cancel) { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private func createPack(animated: Bool) {
        createAnimated = animated
        showingCreate = true
    }

    private static func makePack(name: String, publisher: String, animated: Bool) throws -> StickerPack {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: CGSize(width: 96, height: 96), format: format).image { context in
            UIColor(red: 0, green: 0.5, blue: 1, alpha: 1).setFill()
            context.fill(CGRect(x: 0, y: 0, width: 96, height: 96))
            let symbol = UIImage(systemName: animated ? "play.fill" : "face.smiling.fill")
            symbol?.withTintColor(.white).draw(in: CGRect(x: 24, y: 24, width: 48, height: 48))
        }
        guard let tray = image.pngData() else { throw StickerPackError.invalidImage }
        let pack = try StickerPack(identifier: UUID().uuidString, name: name, publisher: publisher,
                                   trayImagePNGData: tray, publisherWebsite: nil,
                                   privacyPolicyWebsite: nil, licenseAgreementWebsite: nil)
        pack.animated = animated
        return pack
    }

    private func reloadPacks() {
        do { packs = try StickerLibrary.shared.packs() }
        catch { errorMessage = error.localizedDescription }
    }

    private func canAdd(_ pack: StickerPack) -> Bool {
        Interoperability.canSend() && pack.stickers.count >= Limits.MinStickersPerPack
    }

    private func send(_ pack: StickerPack) {
        guard canAdd(pack) else { return }
        isBusy = true
        pack.sendToWhatsApp { _ in isBusy = false }
    }

    private func delete(_ pack: StickerPack) {
        do {
            try StickerLibrary.shared.delete(pack)
            reloadPacks()
        } catch { errorMessage = error.localizedDescription }
    }

    private func exportDatabase() {
        do {
            exportURL = try StickerLibrary.shared.exportDatabase()
            showingExport = true
        } catch { errorMessage = error.localizedDescription }
    }

    private func cleanupExport() {
        if let exportURL { try? FileManager.default.removeItem(at: exportURL) }
        exportURL = nil
    }
}
