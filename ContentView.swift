import SwiftUI
import PhotosUI
import UniformTypeIdentifiers
import UIKit

struct ContentView: View {
    @State private var wallpapers: [Wallpaper] = []
    @State private var selectedPhoto: PhotosPickerItem?
    @State private var showingImporter = false
    @State private var selectedWallpaper: Wallpaper?
    @State private var exportDocument: TendiesDocument?
    @State private var exportName = "Wallpaper.tendies"
    @State private var showingExporter = false
    @State private var favorites: Set<String> = []

    private let columns = [GridItem(.flexible(), spacing: 12),
                           GridItem(.flexible(), spacing: 12)]

    var body: some View {
        NavigationStack {
            ZStack {
                Color(red: 0.035, green: 0.04, blue: 0.055).ignoresSafeArea()

                if wallpapers.isEmpty {
                    emptyState
                } else {
                    ScrollView {
                        LazyVGrid(columns: columns, spacing: 14) {
                            ForEach(wallpapers) { wallpaper in
                                Button {
                                    selectedWallpaper = wallpaper
                                } label: {
                                    WallpaperTile(
                                        wallpaper: wallpaper,
                                        isFavorite: favorites.contains(wallpaper.id)
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(16)
                    }
                }
            }
            .navigationTitle("TENDIES")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        PhotosPicker(selection: $selectedPhoto, matching: .images) {
                            Label("Import from Photos", systemImage: "photo")
                        }
                        Button {
                            showingImporter = true
                        } label: {
                            Label("Import image or .tendies", systemImage: "doc.badge.plus")
                        }
                    } label: {
                        Image(systemName: "plus.circle.fill")
                            .font(.title2)
                            .foregroundStyle(.white)
                    }
                }
            }
            .onAppear(perform: loadWallpapers)
            .onChange(of: selectedPhoto) { _, item in
                Task { await importPhoto(item) }
            }
            .fileImporter(
                isPresented: $showingImporter,
                allowedContentTypes: [.image, .data],
                allowsMultipleSelection: true,
                onCompletion: handleImport
            )
            .sheet(item: $selectedWallpaper) { wallpaper in
                WallpaperDetailView(
                    wallpaper: wallpaper,
                    isFavorite: favorites.contains(wallpaper.id),
                    onFavorite: { toggleFavorite(wallpaper) },
                    onExport: { prepareExport(wallpaper) },
                    onSaveToPhotos: { saveToPhotos(wallpaper) }
                )
                .presentationDetents([.large])
            }
            .fileExporter(
                isPresented: $showingExporter,
                document: exportDocument,
                contentType: .data,
                defaultFilename: exportName
            ) { _ in }
        }
        .tint(.white)
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            Image(systemName: "photo.stack")
                .font(.system(size: 54, weight: .light))
                .foregroundStyle(.white.opacity(0.8))
            Text("YOUR WALLPAPER SPACE")
                .font(.headline.weight(.bold))
                .tracking(2)
                .foregroundStyle(.white)
            Text("Import images or a TENDIES file to start your collection.")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.55))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
            PhotosPicker(selection: $selectedPhoto, matching: .images) {
                Label("Choose from Photos", systemImage: "plus")
                    .font(.headline)
                    .padding(.horizontal, 22)
                    .padding(.vertical, 13)
                    .background(.white, in: Capsule())
                    .foregroundStyle(.black)
            }
            Button("Import Files") { showingImporter = true }
                .foregroundStyle(.white.opacity(0.8))
        }
        .padding()
    }

    @MainActor
    private func importPhoto(_ item: PhotosPickerItem?) async {
        guard let item,
              let data = try? await item.loadTransferable(type: Data.self) else { return }
        addWallpaper(data: data, name: "Wallpaper \(wallpapers.count + 1)")
        selectedPhoto = nil
    }

    private func handleImport(_ result: Result<[URL], Error>) {
        guard case .success(let urls) = result else { return }
        for url in urls {
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }

            guard let data = try? Data(contentsOf: url) else { continue }
            if url.pathExtension.lowercased() == "tendies" {
                guard let package = try? JSONDecoder().decode(TendiesPackage.self, from: data),
                      package.formatVersion == 1,
                      let imageData = package.imageData else { continue }
                addWallpaper(data: imageData, name: package.name)
            } else if UIImage(data: data) != nil {
                addWallpaper(data: data, name: url.deletingPathExtension().lastPathComponent)
            }
        }
    }

    private func addWallpaper(data: Data, name: String) {
        guard UIImage(data: data) != nil else { return }
        let wallpaper = Wallpaper(id: UUID().uuidString, name: name, data: data)
        wallpapers.insert(wallpaper, at: 0)
        persist(wallpaper)
    }

    private func documentsURL() -> URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    private func persist(_ wallpaper: Wallpaper) {
        let package = TendiesPackage(name: wallpaper.name, imageData: wallpaper.data)
        guard let data = try? JSONEncoder().encode(package) else { return }
        let url = documentsURL().appendingPathComponent(wallpaper.id).appendingPathExtension("tendies")
        try? data.write(to: url, options: .atomic)
    }

    private func loadWallpapers() {
        let urls = (try? FileManager.default.contentsOfDirectory(
            at: documentsURL(),
            includingPropertiesForKeys: nil
        )) ?? []
        favorites = Set(UserDefaults.standard.stringArray(forKey: "tendiesFavorites") ?? [])
        wallpapers = Array(urls
            .filter { $0.pathExtension.lowercased() == "tendies" }
            .compactMap { url in
                guard let data = try? Data(contentsOf: url),
                      let package = try? JSONDecoder().decode(TendiesPackage.self, from: data),
                      let image = package.imageData,
                      UIImage(data: image) != nil else { return nil }
                return Wallpaper(id: url.deletingPathExtension().lastPathComponent,
                                 name: package.name, data: image)
            }
            .reversed())
    }

    private func toggleFavorite(_ wallpaper: Wallpaper) {
        if favorites.contains(wallpaper.id) {
            favorites.remove(wallpaper.id)
        } else {
            favorites.insert(wallpaper.id)
        }
        UserDefaults.standard.set(Array(favorites), forKey: "tendiesFavorites")
    }

    private func prepareExport(_ wallpaper: Wallpaper) {
        let package = TendiesPackage(name: wallpaper.name, imageData: wallpaper.data)
        guard let data = try? JSONEncoder().encode(package) else { return }
        exportDocument = TendiesDocument(data: data)
        exportName = wallpaper.name.replacingOccurrences(of: "/", with: "-") + ".tendies"
        showingExporter = true
    }

    private func saveToPhotos(_ wallpaper: Wallpaper) {
        guard let image = UIImage(data: wallpaper.data) else { return }
        UIImageWriteToSavedPhotosAlbum(image, nil, nil, nil)
    }
}

private struct WallpaperTile: View {
    let wallpaper: Wallpaper
    let isFavorite: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Group {
                if let image = UIImage(data: wallpaper.data) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                } else {
                    Color.gray
                }
            }
            .frame(height: 230)
            .frame(maxWidth: .infinity)
            .clipped()
            .clipShape(RoundedRectangle(cornerRadius: 16))

            HStack {
                Text(wallpaper.name)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(1)
                Spacer(minLength: 4)
                if isFavorite {
                    Image(systemName: "heart.fill")
                        .foregroundStyle(.pink)
                }
            }
            .foregroundStyle(.white)
        }
    }
}

private struct WallpaperDetailView: View {
    let wallpaper: Wallpaper
    let isFavorite: Bool
    let onFavorite: () -> Void
    let onExport: () -> Void
    let onSaveToPhotos: () -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()
                VStack(spacing: 18) {
                    if let image = UIImage(data: wallpaper.data) {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFit()
                            .clipShape(RoundedRectangle(cornerRadius: 20))
                            .padding(.horizontal, 12)
                    }
                    Text(wallpaper.name)
                        .font(.headline)
                        .foregroundStyle(.white)
                    HStack(spacing: 12) {
                        actionButton("Save to Photos", icon: "square.and.arrow.down",
                                     action: onSaveToPhotos)
                        actionButton("Export .tendies", icon: "shippingbox",
                                     action: onExport)
                    }
                    Button(action: onFavorite) {
                        Label(isFavorite ? "Remove from Favorites" : "Add to Favorites",
                              systemImage: isFavorite ? "heart.slash" : "heart")
                            .frame(maxWidth: .infinity)
                            .padding()
                            .background(Color.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))
                    }
                    .foregroundStyle(.white)
                }
                .padding()
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .foregroundStyle(.white)
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func actionButton(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity)
                .padding()
                .background(Color.white, in: RoundedRectangle(cornerRadius: 14))
                .foregroundStyle(.black)
        }
    }
}
