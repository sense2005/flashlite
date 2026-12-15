import SwiftUI
import UniformTypeIdentifiers

struct LibraryView: View {
    @StateObject private var lib = SwfLibrary.shared
    @State private var showImporter = false
    @State private var playing: SwfLibrary.Item?
    @State private var renaming: SwfLibrary.Item?
    @State private var newName = ""
    @State private var toast: String?

    var body: some View {
        NavigationView {
            ZStack {
                Color(red: 0.035, green: 0.035, blue: 0.045).ignoresSafeArea()
                if lib.items.isEmpty {
                    emptyState
                } else {
                    List {
                        ForEach(lib.items) { item in
                            row(item)
                                .listRowBackground(Color(red: 0.09, green: 0.085, blue: 0.075))
                        }
                        .onDelete { idx in
                            idx.map { lib.items[$0] }.forEach(lib.delete)
                        }
                    }
                    .listStyle(.plain)
                }
                if let t = toast {
                    VStack { Spacer(); Text(t)
                        .font(.footnote).padding(.horizontal, 14).padding(.vertical, 9)
                        .background(.black.opacity(0.75)).cornerRadius(9).padding(.bottom, 28) }
                    .transition(.opacity)
                }
            }
            .navigationTitle("闪客 FlashLite")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button { showImporter = true } label: { Image(systemName: "plus") }
                }
            }
            .fileImporter(isPresented: $showImporter,
                          allowedContentTypes: Self.swfTypes,
                          allowsMultipleSelection: true) { result in
                switch result {
                case .success(let urls):
                    var imported = 0
                    for u in urls { if (try? lib.importFile(from: u)) != nil { imported += 1 } }
                    show("已导入 \(imported) 个文件")
                case .failure(let e):
                    show("导入失败：\(e.localizedDescription)")
                }
            }
            .fullScreenCover(item: $playing) { item in
                PlayerScreen(item: item)
            }
            .alert("重命名", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
                TextField("文件名", text: $newName)
                Button("取消", role: .cancel) { renaming = nil }
                Button("确定") {
                    if let r = renaming, let nn = lib.rename(r, to: newName) { playing = nil; show("已重命名为 \(nn.name)") }
                    renaming = nil
                }
            }
        }
        .navigationViewStyle(.stack)
        .onAppear { lib.reload() }
    }

    static var swfTypes: [UTType] {
        var t: [UTType] = []
        if let a = UTType(filenameExtension: "swf") { t.append(a) }
        t.append(.data)   // 兜底：允许选任意文件
        return t
    }

    private var emptyState: some View {
        VStack(spacing: 14) {
            Image(systemName: "bolt.circle").font(.system(size: 54)).foregroundColor(.orange.opacity(0.75))
            Text("还没有 Flash 文件").font(.headline).foregroundColor(.secondary)
            Text("点右上角 ＋ 从「文件」导入 .swf\n也可以在 Safari 下载后共享到本 App")
                .font(.footnote).multilineTextAlignment(.center).foregroundColor(.secondary)
            Button { showImporter = true } label: {
                Text("导入 SWF").fontWeight(.semibold)
                    .padding(.horizontal, 22).padding(.vertical, 11)
                    .background(Color.orange.opacity(0.85)).foregroundColor(.black).cornerRadius(11)
            }
            .padding(.top, 6)
        }
    }

    private func row(_ item: SwfLibrary.Item) -> some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 10).fill(Color.orange.opacity(0.14)).frame(width: 44, height: 44)
                Text("SWF").font(.system(size: 11, weight: .bold)).foregroundColor(.orange)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(item.name).font(.system(size: 15, weight: .semibold)).lineLimit(1)
                Text("\(item.sizeText) · \(item.ext)").font(.caption2).foregroundColor(.secondary)
            }
            Spacer()
            Button { playing = item } label: {
                Image(systemName: "play.circle.fill").font(.system(size: 27)).foregroundColor(.orange)
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .onTapGesture { playing = item }
        .contextMenu {
            Button { renaming = item; newName = item.name } label: { Label("重命名", systemImage: "pencil") }
            Button(role: .destructive) { lib.delete(item) } label: { Label("删除", systemImage: "trash") }
        }
    }

    private func show(_ s: String) {
        withAnimation { toast = s }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { withAnimation { toast = nil } }
    }
}