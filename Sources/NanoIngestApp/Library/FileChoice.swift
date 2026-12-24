import SwiftUI
import NanoIngestCore

struct FileChoice: View {
    let title: String
    let icon: String
    let folder: FolderReference
    let hint: String
    let choose: () -> Void

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundStyle(.secondary)
                .frame(width: 28)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline)
                Text(folder.isConfigured ? folder.displayPath : hint)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .truncationMode(.middle)
                    .help(folder.isConfigured ? folder.displayPath : hint)
            }
            Spacer()
            if folder.isConfigured {
                Button("更改…", action: choose).accessibilityHint(title)
            } else {
                Button("选择…", action: choose).accessibilityHint(title)
            }
        }
        .padding(.vertical, 12)
    }
}
