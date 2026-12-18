import SwiftUI

struct CreatePackView: View {
    let animated: Bool
    let onCreate: (String, String) -> Void
    let onCancel: () -> Void
    @State private var name = ""
    @State private var publisher = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("Dettagli") {
                    TextField("Nome pacchetto", text: $name).textInputAutocapitalization(.words)
                    TextField("Autore", text: $publisher).textInputAutocapitalization(.words)
                }
                Section {
                    Label(animated ? "Pacchetto animato · WebP" : "Pacchetto statico · PNG", systemImage: animated ? "play.rectangle" : "photo")
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Nuovo pacchetto")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annulla", action: onCancel) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Crea") { onCreate(name.trimmingCharacters(in: .whitespacesAndNewlines), publisher.trimmingCharacters(in: .whitespacesAndNewlines)) }
                        .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || publisher.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}
