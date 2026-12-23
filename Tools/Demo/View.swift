// Appended to the temporary copy of ContentView to select a tab without a click.
extension ContentView {
    init(demoSection: String) {
        _selection = State(initialValue: SidebarSection(rawValue: demoSection))
    }
}
