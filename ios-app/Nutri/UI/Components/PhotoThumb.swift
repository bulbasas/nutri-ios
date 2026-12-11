import SwiftUI
import UIKit

/// The person's own photos by id: from memory, else from the server. `AppModel` makes one for the account and puts it into the environment.
@MainActor
final class PhotoLibrary {
    private let load: @Sendable (_ id: String) async throws -> Data
    private let cache = NSCache<NSString, UIImage>()
    private var running: [String: Task<UIImage?, Never>] = [:]

    init(load: @escaping @Sendable (_ id: String) async throws -> Data) {
        self.load = load
        cache.countLimit = 120
    }

    func known(_ id: String) -> UIImage? { cache.object(forKey: id as NSString) }
    /// Just taken on this phone: no need to ask the server for it.
    func remember(_ image: UIImage, id: String) { cache.setObject(image, forKey: id as NSString) }

    /// nil: it could not be loaded. The next call tries again.
    func image(_ id: String) async -> UIImage? {
        if let image = known(id) { return image }
        if let task = running[id] { return await task.value }
        let load = load
        let task = Task<UIImage?, Never> {
            guard let data = try? await load(id), let image = UIImage(data: data) else { return nil }
            return await image.byPreparingForDisplay() ?? image
        }
        running[id] = task
        let image = await task.value
        running[id] = nil
        if let image { remember(image, id: id) }
        return image
    }
}

private struct PhotoLibraryKey: EnvironmentKey {
    static let defaultValue: PhotoLibrary? = nil
}
extension EnvironmentValues {
    var photoLibrary: PhotoLibrary? {
        get { self[PhotoLibraryKey.self] }
        set { self[PhotoLibraryKey.self] = newValue }
    }
}

/// A photo that fills the space it is given; gray until it has come. For the head of a recipe; rows take `PhotoThumb`.
struct PhotoImage: View {
    let photoID: String
    @Environment(\.photoLibrary) private var library
    @State private var image: UIImage?

    var body: some View {
        Theme.field
            .overlay {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                }
            }
            .clipped()
            .task(id: photoID) {
                image = library?.known(photoID)
                if image == nil { image = await library?.image(photoID) }
            }
            .accessibilityHidden(true)
    }
}

/// A small square photo in a row. Without a photo: the first letter of `name` on gray, or nothing when there is no name either.
///
///     PhotoThumb(photoID: entry.photoID)
///     PhotoThumb(photoID: recipe.photoID, name: recipe.name)
struct PhotoThumb: View {
    private let photoID: String?
    private let name: String?
    @ScaledMetric(relativeTo: .body) private var side: CGFloat = 56

    init(photoID: String?, name: String? = nil) {
        self.photoID = photoID
        self.name = name
    }

    var body: some View {
        if let photoID {
            PhotoImage(photoID: photoID)
                .frame(width: shown, height: shown)
                .clipShape(shape)
        } else if let letter = name?.first(where: { $0.isLetter || $0.isNumber }) {
            Text(verbatim: String(letter).uppercased())
                .font(Typo.section)
                .foregroundStyle(Theme.ink2)
                .frame(width: shown, height: shown)
                .background(Theme.field, in: shape)
                .accessibilityHidden(true)
        }
    }

    /// It grows with the text, but leaves room for it.
    private var shown: CGFloat { min(side, 88) }
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: Radius.r2, style: .continuous) }
}

#Preview("Photo thumbnails") {
    HStack(spacing: Space.s4) {
        PhotoThumb(photoID: "not-loaded")
        PhotoThumb(photoID: nil, name: "Bowl with salmon")
    }
    .padding(Space.s5)
    .background(Theme.bg)
}
