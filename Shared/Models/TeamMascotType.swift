import SwiftUI

// Lifted verbatim from the iOS views so both apps share it (Mac native rebuild, 14 Dec 2026).

enum TeamMascotType: String, CaseIterable, Codable {
    case tiger, snowLeopard, leopard, alligator, cobra
    case mastiff, yak, takin, horse, bear
    case monkey, eagle, squirrel, deer, falcon
    case panda, redPanda, pangolin, salamander, crane
    
    var displayName: String {
        switch self {
        case .tiger: return "Strikers"
        case .snowLeopard: return "Shadows"
        case .leopard: return "Claws"
        case .alligator: return "Jaws"
        case .cobra: return "Venom"
        case .mastiff: return "Guardians"
        case .yak: return "Stampede"
        case .takin: return "Torment"
        case .horse: return "Horsepower"
        case .bear: return "Rage"
        case .monkey: return "Mayhem"
        case .eagle: return "Talons"
        case .squirrel: return "Gliders"
        case .deer: return "Swift"
        case .falcon: return "Dive"
        case .panda: return "Fury"
        case .redPanda: return "Flames"
        case .pangolin: return "Armor"
        case .salamander: return "Salamander"
        case .crane: return "Flight"
        }
    }
    
    var fullName: String {
        switch self {
        case .tiger: return "Siberian Strikers"
        case .snowLeopard: return "Snow Leopard Shadows"
        case .leopard: return "Clouded Leopard Claws"
        case .alligator: return "Chinese Alligator Jaws"
        case .cobra: return "King Cobra Venom"
        case .mastiff: return "Tibetan Mastiff Guardians"
        case .yak: return "Wild Yak Stampede"
        case .takin: return "Takin Torment"
        case .horse: return "Przewalski Horsepower"
        case .bear: return "Moon Bear Rage"
        case .monkey: return "Golden Monkey Mayhem"
        case .eagle: return "Golden Eagle Talons"
        case .squirrel: return "Flying Squirrel Gliders"
        case .deer: return "Sika Deer Swift"
        case .falcon: return "Peregrine Falcon Dive"
        case .panda: return "Giant Panda Fury"
        case .redPanda: return "Red Panda Flames"
        case .pangolin: return "Pangolin Armor"
        case .salamander: return "Giant Salamander"
        case .crane: return "Red-Crowned Crane Flight"
        }
    }
    
    var shortName: String {
        switch self {
        case .tiger: return "STR"
        case .snowLeopard: return "SLS"
        case .leopard: return "CLC"
        case .alligator: return "JAW"
        case .cobra: return "VNM"
        case .mastiff: return "TMG"
        case .yak: return "YAK"
        case .takin: return "TAK"
        case .horse: return "PHP"
        case .bear: return "MBR"
        case .monkey: return "GMM"
        case .eagle: return "GET"
        case .squirrel: return "GLI"
        case .deer: return "SDS"
        case .falcon: return "PFD"
        case .panda: return "GPF"
        case .redPanda: return "RPF"
        case .pangolin: return "PAN"
        case .salamander: return "SAL"
        case .crane: return "RCF"
        }
    }
    
    /// Fallback SF Symbol for when custom mascot isn't available
    var fallbackIcon: String {
        switch self {
        case .tiger: return "cat.fill"
        case .snowLeopard: return "snowflake.circle.fill"
        case .leopard: return "pawprint.circle.fill"
        case .alligator: return "mouth.fill"
        case .cobra: return "bolt.circle.fill"
        case .mastiff: return "dog.circle.fill"
        case .yak: return "hurricane"
        case .takin: return "mountain.2.circle.fill"
        case .horse: return "hare.fill"
        case .bear: return "moon.circle.fill"
        case .monkey: return "figure.climbing"
        case .eagle: return "bird.circle.fill"
        case .squirrel: return "wind.circle.fill"
        case .deer: return "leaf.circle.fill"
        case .falcon: return "arrow.down.circle.fill"
        case .panda: return "circle.hexagongrid.circle.fill"
        case .redPanda: return "flame.circle.fill"
        case .pangolin: return "shield.checkered"
        case .salamander: return "drop.circle.fill"
        case .crane: return "bird.fill"
        }
    }
    
    var primaryColorHex: String {
        switch self {
        case .tiger: return "#F97316"
        case .snowLeopard: return "#94A3B8"
        case .leopard: return "#FBBF24"
        case .alligator: return "#22C55E"
        case .cobra: return "#10B981"
        case .mastiff: return "#B45309"
        case .yak: return "#78716C"
        case .takin: return "#EAB308"
        case .horse: return "#A16207"
        case .bear: return "#1F2937"
        case .monkey: return "#F59E0B"
        case .eagle: return "#CA8A04"
        case .squirrel: return "#6B7280"
        case .deer: return "#84CC16"
        case .falcon: return "#3B82F6"
        case .panda: return "#1F2937"
        case .redPanda: return "#DC2626"
        case .pangolin: return "#A8A29E"
        case .salamander: return "#854D0E"
        case .crane: return "#EF4444"
        }
    }
    
    var secondaryColorHex: String {
        switch self {
        case .tiger: return "#7C2D12"
        case .snowLeopard: return "#1E293B"
        case .leopard: return "#78350F"
        case .alligator: return "#14532D"
        case .cobra: return "#064E3B"
        case .mastiff: return "#451A03"
        case .yak: return "#292524"
        case .takin: return "#713F12"
        case .horse: return "#422006"
        case .bear: return "#EF4444"
        case .monkey: return "#166534"
        case .eagle: return "#1C1917"
        case .squirrel: return "#1F2937"
        case .deer: return "#365314"
        case .falcon: return "#1E3A8A"
        case .panda: return "#F9FAFB"
        case .redPanda: return "#F97316"
        case .pangolin: return "#44403C"
        case .salamander: return "#1C1917"
        case .crane: return "#F5F5F4"
        }
    }
    
    var accentColorHex: String {
        switch self {
        case .tiger: return "#FBBF24"
        case .snowLeopard: return "#E2E8F0"
        case .leopard: return "#FDE68A"
        case .alligator: return "#4ADE80"
        case .cobra: return "#6EE7B7"
        case .mastiff: return "#D97706"
        case .yak: return "#A8A29E"
        case .takin: return "#FDE047"
        case .horse: return "#CA8A04"
        case .bear: return "#374151"
        case .monkey: return "#FCD34D"
        case .eagle: return "#EAB308"
        case .squirrel: return "#9CA3AF"
        case .deer: return "#A3E635"
        case .falcon: return "#60A5FA"
        case .panda: return "#FFFFFF"
        case .redPanda: return "#FCA5A5"
        case .pangolin: return "#D6D3D1"
        case .salamander: return "#A16207"
        case .crane: return "#FCA5A5"
        }
    }
}
