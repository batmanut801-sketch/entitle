import SwiftUI

struct ContentView: View {
    @StateObject private var store = EntitleStore()
    @State private var pickerMode: PickerMode?

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.background.ignoresSafeArea()
                if store.isShowingResults {
                    ResultsView(pickerMode: $pickerMode)
                } else {
                    OpenView(pickerMode: $pickerMode)
                }
            }
            .sheet(item: $store.exportResult) { result in
                ExportConfirmationView(result: result)
                    .environmentObject(store)
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.visible)
            }
            .toolbar {
                if store.isShowingResults {
                    ToolbarItem(placement: .topBarLeading) {
                        Button {
                            pickerMode = .ipa
                        } label: {
                            Label("Open IPA", systemImage: "folder")
                        }
                        .disabled(store.busy)
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Menu {
                            Button {
                                pickerMode = .ipa
                            } label: {
                                Label("Open another IPA", systemImage: "doc.badge.plus")
                            }
                            Button {
                                pickerMode = .entitlements
                            } label: {
                                Label("Import .entitlements", systemImage: "square.and.arrow.down")
                            }
                        } label: {
                            Image(systemName: "ellipsis.circle")
                        }
                    }
                }
            }
            .navigationTitle(store.isShowingResults ? "Entitle" : "")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Theme.background, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
        }
        .tint(Theme.accent)
        .preferredColorScheme(.dark)
        .sheet(item: $pickerMode) { mode in
            DocumentPicker(
                onPick: { urls in
                    pickerMode = nil
                    store.handlePicked(urls: urls, mode: mode)
                },
                onCancel: { pickerMode = nil }
            )
            .ignoresSafeArea()
        }
        .alert(item: $store.alert) { info in
            Alert(
                title: Text(info.title),
                message: Text(info.message),
                dismissButton: .default(Text("OK"))
            )
        }
        .onOpenURL { url in
            store.handleOpenURL(url)
        }
        .environmentObject(store)
    }
}
