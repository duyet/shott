struct GradientPreset: Identifiable, Sendable {
    let id: String
    let name: String
    /// 2 to 4 stops, first to last.
    let colors: [RGBA]
}

enum BackdropPresets {
    static let gradients: [GradientPreset] = [
        GradientPreset(id: "ocean", name: "Ocean", colors: [c(0x0EA5E9), c(0x2563EB), c(0x4F46E5)]),
        GradientPreset(id: "dusk", name: "Dusk", colors: [c(0xFB923C), c(0xEC4899), c(0x7C3AED)]),
        GradientPreset(id: "sorbet", name: "Sorbet", colors: [c(0xFDA4AF), c(0xFDBA74), c(0xFDE68A)]),
        GradientPreset(id: "mint", name: "Mint", colors: [c(0x34D399), c(0x22D3EE)]),
        GradientPreset(id: "ember", name: "Ember", colors: [c(0xF97316), c(0xDC2626), c(0x7F1D1D)]),
        GradientPreset(id: "lagoon", name: "Lagoon", colors: [c(0x2DD4BF), c(0x0EA5E9), c(0x1E3A8A)]),
        GradientPreset(id: "orchid", name: "Orchid", colors: [c(0xE879F9), c(0x8B5CF6), c(0x3B82F6)]),
        GradientPreset(id: "citrus", name: "Citrus", colors: [c(0xFDE047), c(0xA3E635), c(0x22C55E)]),
        GradientPreset(id: "slate", name: "Slate", colors: [c(0x64748B), c(0x334155), c(0x0F172A)]),
        GradientPreset(id: "peach", name: "Peach", colors: [c(0xFFE4D6), c(0xFFB4A2), c(0xE5989B)]),
        GradientPreset(id: "lavender", name: "Lavender", colors: [c(0xDDD6FE), c(0xC4B5FD), c(0xA5B4FC)]),
        GradientPreset(id: "forest", name: "Forest", colors: [c(0x14532D), c(0x15803D), c(0x65A30D)]),
        GradientPreset(id: "candy", name: "Candy", colors: [c(0xF472B6), c(0xC084FC), c(0x60A5FA)]),
        GradientPreset(id: "sunrise", name: "Sunrise", colors: [c(0xFEF08A), c(0xFB923C), c(0xF43F5E)]),
        GradientPreset(id: "glacier", name: "Glacier", colors: [c(0xE0F2FE), c(0x7DD3FC), c(0x818CF8)]),
        GradientPreset(id: "graphite", name: "Graphite", colors: [c(0x27272A), c(0x52525B), c(0xA1A1AA)]),
        GradientPreset(id: "coral", name: "Coral", colors: [c(0xFF8A65), c(0xFF5E62)]),
        GradientPreset(id: "midnight", name: "Midnight", colors: [c(0x0F172A), c(0x1E1B4B), c(0x581C87)]),
    ]

    static let solids: [RGBA] = [
        c(0xFFFFFF), c(0xF4F4F5), c(0x18181B), c(0x000000), c(0xFF6B5E), c(0x3B82F6), c(0x22C55E), c(0xFACC15),
    ]

    /// Asset names in Wallpapers.xcassets (loaded through `Wallpaper.image(named:)`).
    static let wallpaperIDs = [
        "meadow", "sorbet", "launch", "holo", "dune", "lagoon",
        "bloom", "pixel-sky", "mist", "mint", "canyon", "aurora",
    ]

    private static func c(_ hex: UInt32) -> RGBA {
        RGBA(Double((hex >> 16) & 0xFF) / 255, Double((hex >> 8) & 0xFF) / 255, Double(hex & 0xFF) / 255)
    }
}
