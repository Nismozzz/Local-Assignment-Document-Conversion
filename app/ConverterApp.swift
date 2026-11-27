import SwiftUI

@main
struct ConverterApp: App {
    @StateObject private var model = ConversionModel()

    var body: some Scene {
        WindowGroup("本地文档转换") {
            ConverterView(model: model)
                .frame(minWidth: 890, minHeight: 590)
        }
        .defaultSize(width: 1040, height: 700)
        .commands {
            CommandGroup(replacing: .newItem) {}
        }
    }
}
