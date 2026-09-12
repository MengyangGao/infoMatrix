import Foundation
import SwiftUI
import UniformTypeIdentifiers

private let backupByteLimit = 64 * 1024 * 1024

struct LibraryBackupDocument: FileDocument {
    static let readableContentTypes: [UTType] = [.json]
    var text: String
    init(text: String) { self.text = text }
    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents,
              data.count <= backupByteLimit,
              let value = String(data: data, encoding: .utf8) else { throw CocoaError(.fileReadCorruptFile) }
        text = value
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: Data(text.utf8))
    }
}

struct LibraryBackupSheet: View {
    @ObservedObject var state: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var importing = false
    @State private var exporting = false
    @State private var working = false
    @State private var exportDocument: LibraryBackupDocument?
    @State private var message: String?
    @State private var failed = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    Image(systemName: "externaldrive.badge.checkmark")
                        .font(.system(size: 32)).foregroundStyle(.tint)
                    Text("让积累留在自己手中")
                        .font(.title2.weight(.semibold))
                    Text("将订阅、分组、文章正文、随想和阅读状态保存为一个可携带的文件。")
                        .foregroundStyle(.secondary)
                    GroupBox {
                        VStack(alignment: .leading, spacing: 12) {
                            Label("保存资料库", systemImage: "arrow.down.document")
                                .font(.headline)
                            Text("还包含资料库设置和同步记录。备份不加密，请保存在可信位置。")
                                .font(.callout).foregroundStyle(.secondary)
                            Button("导出备份…") { Task { await exportBackup() } }
                                .buttonStyle(.borderedProminent)
                        }.frame(maxWidth: .infinity, alignment: .leading).padding(8)
                    }
                    GroupBox {
                        VStack(alignment: .leading, spacing: 12) {
                            Label("从备份恢复", systemImage: "arrow.up.document")
                                .font(.headline)
                            Text("仅可恢复到全新的空资料库。已有内容、设置或同步记录时会拒绝恢复；失败时不会留下部分数据。")
                                .font(.callout).foregroundStyle(.secondary)
                            Button("选择备份文件…") { importing = true }
                                .buttonStyle(.bordered)
                        }.frame(maxWidth: .infinity, alignment: .leading).padding(8)
                    }
                    if working { ProgressView("正在处理资料库…") }
                    if let message {
                        Text(message).font(.callout)
                            .foregroundStyle(failed ? Color.red : Color.secondary)
                            .accessibilityIdentifier("backup-status")
                    }
                    Text("最多 64 MiB · 不包含设备缓存、待发通知和网络日志。OPML 仅备份订阅。")
                        .font(.caption).foregroundStyle(.secondary)
                }.padding(24)
            }
            .navigationTitle("资料库备份与恢复")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() }.disabled(working) } }
            .disabled(working || state.isLoading)
        }
        #if os(macOS)
        .frame(width: 500, height: 660)
        #endif
        .interactiveDismissDisabled(working)
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            Task { await importBackup(result) }
        }
        .fileExporter(isPresented: $exporting, document: exportDocument, contentType: .json, defaultFilename: "InfoMatrix-Library-\(Date.now.formatted(.iso8601.year().month().day().dateSeparator(.dash)))") { result in
            switch result {
            case .success: message = "资料库备份已保存"; failed = false
            case .failure(let error): message = error.localizedDescription; failed = true
            }
            exportDocument = nil
        }
    }

    private func exportBackup() async {
        working = true
        defer { working = false }
        if let text = await state.exportLibraryBackup() {
            exportDocument = LibraryBackupDocument(text: text)
            exporting = true
            message = nil
        } else { message = state.errorMessage; failed = true }
    }

    private func importBackup(_ result: Result<URL, Error>) async {
        working = true
        defer { working = false }
        do {
            let url = try result.get()
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            let text = try await Task.detached(priority: .userInitiated) {
                let file = try FileHandle(forReadingFrom: url)
                defer { try? file.close() }
                let data = try file.read(upToCount: backupByteLimit + 1) ?? Data()
                guard data.count <= backupByteLimit else { throw NSError(domain: "InfoMatrix", code: 1, userInfo: [NSLocalizedDescriptionKey: "备份文件超过 64 MiB 限制"]) }
                guard let text = String(data: data, encoding: .utf8) else { throw CocoaError(.fileReadCorruptFile) }
                return text
            }.value
            failed = !(await state.restoreLibraryBackup(archiveJSON: text))
            message = failed ? state.errorMessage : state.statusMessage
        } catch { message = error.localizedDescription; failed = true }
    }
}
