import SwiftUI
import PhotosUI

/// Photos live in the app's own folder. Nothing is uploaded anywhere.
struct PhotoStrip: View {
    @Binding var photoIDs: [String]
    var limit: Int = 6

    @State private var pickerItem: PhotosPickerItem?
    @State private var failed = false
    @Environment(\.tideTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            FieldLabel(text: "Photos")

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(photoIDs, id: \.self) { id in
                        ZStack(alignment: .topTrailing) {
                            if let image = Persistence.shared.loadPhoto(id) {
                                Image(uiImage: image)
                                    .resizable()
                                    .scaledToFill()
                                    .frame(width: 96, height: 96)
                                    .clipShape(RoundedRectangle(cornerRadius: 14))
                                    .overlay(RoundedRectangle(cornerRadius: 14)
                                        .strokeBorder(theme.line, lineWidth: 2))
                            } else {
                                RoundedRectangle(cornerRadius: 14)
                                    .fill(theme.fieldFill)
                                    .frame(width: 96, height: 96)
                                    .overlay(Text("Missing").font(Typo.small).foregroundStyle(theme.muted))
                            }
                            Button {
                                Persistence.shared.deletePhoto(id)
                                photoIDs.removeAll { $0 == id }
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 10, weight: .black))
                                    .foregroundStyle(.white)
                                    .frame(width: 24, height: 24)
                                    .background(Circle().fill(Palette.coral))
                            }
                            .offset(x: 7, y: -7)
                        }
                    }

                    if photoIDs.count < limit {
                        PhotosPicker(selection: $pickerItem, matching: .images) {
                            VStack(spacing: 6) {
                                Image(systemName: "plus")
                                    .font(.system(size: 18, weight: .bold))
                                Text("ADD")
                                    .font(Typo.small).tracking(1)
                            }
                            .foregroundStyle(Palette.teal)
                            .frame(width: 96, height: 96)
                            .background(RoundedRectangle(cornerRadius: 14).fill(theme.fieldFill))
                            .overlay(RoundedRectangle(cornerRadius: 14)
                                .strokeBorder(Palette.teal.opacity(0.6), lineWidth: 2))
                        }
                    }
                }
                .padding(.vertical, 8)
            }

            if failed {
                Text("That image could not be read. Try another one.")
                    .font(Typo.caption)
                    .foregroundStyle(Palette.coral)
            }
        }
        .onChange(of: pickerItem) { _, item in
            guard let item else { return }
            Task {
                failed = false
                if let data = try? await item.loadTransferable(type: Data.self),
                   let id = Persistence.shared.writePhoto(data) {
                    photoIDs.append(id)
                } else {
                    failed = true
                }
                pickerItem = nil
            }
        }
    }
}

struct SinglePhotoPicker: View {
    @Binding var photoID: String?

    @State private var pickerItem: PhotosPickerItem?
    @Environment(\.tideTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            FieldLabel(text: "Photo")
            if let photoID, let image = Persistence.shared.loadPhoto(photoID) {
                ZStack(alignment: .topTrailing) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(height: 180)
                        .frame(maxWidth: .infinity)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(theme.line, lineWidth: 2))
                    Button {
                        Persistence.shared.deletePhoto(photoID)
                        self.photoID = nil
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 11, weight: .black))
                            .foregroundStyle(.white)
                            .frame(width: 28, height: 28)
                            .background(Circle().fill(Palette.coral))
                    }
                    .padding(8)
                }
            } else {
                PhotosPicker(selection: $pickerItem, matching: .images) {
                    HStack(spacing: 8) {
                        Image(systemName: "photo")
                        Text("ADD A PHOTO").font(Typo.small).tracking(1.2)
                    }
                    .foregroundStyle(Palette.teal)
                    .frame(maxWidth: .infinity)
                    .frame(height: 54)
                    .overlay(RoundedRectangle(cornerRadius: 16)
                        .strokeBorder(Palette.teal.opacity(0.6), lineWidth: 2))
                }
            }
        }
        .onChange(of: pickerItem) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self) {
                    photoID = Persistence.shared.writePhoto(data)
                }
                pickerItem = nil
            }
        }
    }
}

struct PhotoRow: View {
    let photoIDs: [String]
    var height: CGFloat = 110

    var body: some View {
        if !photoIDs.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(photoIDs, id: \.self) { id in
                        if let image = Persistence.shared.loadPhoto(id) {
                            Image(uiImage: image)
                                .resizable()
                                .scaledToFill()
                                .frame(width: height, height: height)
                                .clipShape(RoundedRectangle(cornerRadius: 14))
                                .overlay(RoundedRectangle(cornerRadius: 14)
                                    .strokeBorder(Palette.anchor, lineWidth: 2))
                        }
                    }
                }
            }
        }
    }
}
