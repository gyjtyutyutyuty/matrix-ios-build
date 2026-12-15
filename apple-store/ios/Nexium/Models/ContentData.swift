import Foundation

/// Shipped content: store catalogue, tutorials, news and socials.
/// Kept in Swift so the app has no network dependency for the shell.
enum ContentData {
    static let storeProducts: [StoreProduct] = [
        StoreProduct(id: "pass-basic", name: "Pase Básico", subtitle: "Escuadrón · 1 temporada", price: 79, tag: nil, glyph: "ticket"),
        StoreProduct(id: "pass-elite", name: "Pase Élite", subtitle: "Escuadrón · tokens + misiones", price: 249, tag: "TOP", glyph: "star"),
        StoreProduct(id: "pass-elite-plus", name: "Pase Élite Plus", subtitle: "20 niveles + 400 tokens", price: 599, tag: nil, glyph: "bolt"),
        StoreProduct(id: "diamonds-100", name: "100 diamantes", subtitle: "Entrega inmediata", price: 35, tag: nil, glyph: "diamond"),
        StoreProduct(id: "diamonds-500", name: "500 diamantes", subtitle: "Bonus +25", price: 169, tag: nil, glyph: "diamond"),
        StoreProduct(id: "diamonds-1000", name: "1.000 diamantes", subtitle: "Bonus +80", price: 319, tag: "VALOR", glyph: "diamond"),
        StoreProduct(id: "weekly", name: "Membresía Semanal", subtitle: "140 diamantes + recompensas", price: 99, tag: nil, glyph: "calendar"),
        StoreProduct(id: "monthly", name: "Membresía Mensual", subtitle: "450 diamantes + recompensas", price: 259, tag: nil, glyph: "calendar"),
        StoreProduct(id: "level-up", name: "Subida de Nivel", subtitle: "Nivel 1 → 70", price: 449, tag: nil, glyph: "chart"),
        StoreProduct(id: "rank-boost", name: "Impulso de Rango", subtitle: "Heroico garantizado", price: 899, tag: "PRO", glyph: "shield"),
        StoreProduct(id: "renombre", name: "Cambio de Nombre", subtitle: "Incluye tarjeta de renombre", price: 129, tag: nil, glyph: "pencil"),
        StoreProduct(id: "sensi", name: "Pack Sensibilidad", subtitle: "Configuración pro importable", price: 49, tag: nil, glyph: "sliders"),
    ]


    static let aimPatches: [AimPatch] = [
        AimPatch(
            id: "head",
            name: "CABEZA",
            project: "CABEZA",
            subtitle: "Anclaje a cabeza",
            detail: "El asistente prioriza la cabeza. El paquete más directo del loadout.",
            group: "loadout",
            badge: "LOADOUT",
            file: "head.NEXIUM",
            size: 48138,
            sha256: "7087a8f523c3e55ab770ab19d83faccccba24874493b67f96aa14c7c829d8f9b",
            packageID: "668D6990-D407-439F-8846-2AC6E03498BA",
            target: "Free Fire MAX",
            bundle: "com.dts.freefiremax",
            version: "2026-10-30T01:04:54.592Z",
            order: 1
        ),
        AimPatch(
            id: "neck",
            name: "CUELLO",
            project: "CUELLO",
            subtitle: "Anclaje al cuello",
            detail: "Corrige al cuello y sube solo en el remate. Transición más suave que HEAD.",
            group: "loadout",
            badge: "LOADOUT",
            file: "neck.NEXIUM",
            size: 48138,
            sha256: "d3b81594d735836530d0dfb1df733cce079c188a9b9142c9005b70b47f0ab58f",
            packageID: "74028F92-DE35-43F0-8E40-423D10EE3D42",
            target: "Free Fire MAX",
            bundle: "com.dts.freefiremax",
            version: "2026-11-02T20:40:34.196Z",
            order: 2
        ),
        AimPatch(
            id: "drag",
            name: "DRAG",
            project: "HS PESSCOSO",
            subtitle: "Arrastre de pecho",
            detail: "Seguimiento con arrastre sobre el pecho, pensado para ráfagas y recoil bajo.",
            group: "loadout",
            badge: "LOADOUT",
            file: "drag.NEXIUM",
            size: 48145,
            sha256: "de3131ae8565d2d44c7ba67dc5e11c7df17e57dcaa5c6e58dfb85eb6eb206615",
            packageID: "6E3DE2CA-1F8D-435F-A366-7692994D0094",
            target: "Free Fire MAX",
            bundle: "com.dts.freefiremax",
            version: "2026-11-11T05:06:46.755Z",
            order: 3
        ),
        AimPatch(
            id: "pecho",
            name: "PECHO",
            project: "HS SLA PECHO",
            subtitle: "Anclaje al pecho",
            detail: "Anclaje estable al pecho. El paquete de media distancia del loadout.",
            group: "loadout",
            badge: "LOADOUT",
            file: "pecho.NEXIUM",
            size: 48146,
            sha256: "f2fb1a59f88c119014a79ec834bd660f4859d60a67c9cd8c028309453c3bc3de",
            packageID: "6A510E8A-A467-48D3-B81D-7B6E482FEFCB",
            target: "Free Fire MAX",
            bundle: "com.dts.freefiremax",
            version: "2026-11-02T20:40:34.196Z",
            order: 4
        ),
        AimPatch(
            id: "pecho3105",
            name: "Pecho3105",
            project: "Aimbot Pecho",
            subtitle: "Variante 3105 · pecho",
            detail: "Versión 3105 del anclaje al pecho. Se conserva por compatibilidad.",
            group: "legacy",
            badge: "3105",
            file: "pecho3105.NEXIUM",
            size: 47574,
            sha256: "b8bc85b1d2f0d10d1a6e93c8ecb4606c87f161756c3ad0af079bfde53f74d2b9",
            packageID: "68F2ACB2-2464-4CC3-ABFA-30D29077A81B",
            target: "Free Fire MAX",
            bundle: "com.dts.freefiremax",
            version: "2026-11-04T01:29:57.677Z",
            order: 5
        ),
        AimPatch(
            id: "cuello3105",
            name: "CUELLO3105",
            project: "Aimbot Pecho",
            subtitle: "Variante 3105 · cuello",
            detail: "Versión 3105 del anclaje al cuello. Se conserva por compatibilidad.",
            group: "legacy",
            badge: "3105",
            file: "cuello3105.NEXIUM",
            size: 47575,
            sha256: "04c1ad6f2f9faf2e602a792c95047c95a9e26c8f5c16e14a790a7205296628b9",
            packageID: "0F13736C-D7A2-4E02-AC21-40DFC8463F89",
            target: "Free Fire MAX",
            bundle: "com.dts.freefiremax",
            version: "2026-11-04T01:29:57.677Z",
            order: 6
        ),
        AimPatch(
            id: "cuello-drag",
            name: "Cuello y Drag",
            project: "Drag con Cuello",
            subtitle: "Cuello + arrastre",
            detail: "Combina corrección al cuello con arrastre. El paquete mixto del catálogo.",
            group: "legacy",
            badge: "MIX",
            file: "cuello-drag.NEXIUM",
            size: 48151,
            sha256: "5b6319e548588b0996176e59a7ef07a1746f703a2d57f100fef0bd1cf3593e46",
            packageID: "730F4929-EAF2-47D8-8EC1-39210322E46F",
            target: "Free Fire MAX",
            bundle: "com.dts.freefiremax",
            version: "2026-11-14T18:12:52.652Z",
            order: 7
        ),
        AimPatch(
            id: "holo-blue",
            name: "HOLO BLUE",
            project: "Holo Blue MAX",
            subtitle: "Skin holográfica azul",
            detail: "Cristal azul sobre el arma con el núcleo magenta intacto. Shaders de Free Fire MAX.",
            group: "holo",
            badge: "HOLO",
            file: "holo-blue.NEXIUM",
            size: 1460252,
            sha256: "c52d15fae369ed37355d0c464f2d9ff1a7e84315a68e26edd08e9f8a318b77e2",
            packageID: "4D6E56CB-5D86-4783-879F-90EEA7B6C9A1",
            target: "Free Fire MAX",
            bundle: "com.dts.freefiremax",
            version: "2026-12-13T18:30:00.000Z",
            order: 8
        ),
    ]

    static let tutorials: [Tutorial] = [
        Tutorial(
            id: "sensibilidad",
            title: "Sensibilidad perfecta",
            subtitle: "Cabeza constante en cualquier rango",
            minutes: 6,
            level: "Esencial",
            points: [
                "General 92 · Punto rojo 96 · Mira 2x 88",
                "DPI bajo, giro con antebrazo, no con muñeca",
                "Prueba 10 minutos en Entrenamiento antes de ranked",
            ]
        ),
        Tutorial(
            id: "rush",
            title: "Rush táctico",
            subtitle: "Entrar primero y salir vivo",
            minutes: 8,
            level: "Intermedio",
            points: [
                "Entra por esquina, nunca por puerta directa",
                "Granada de humo tapando la línea del francotirador",
                "Salto + movimiento lateral mientras disparas",
            ]
        ),
        Tutorial(
            id: "personaje",
            title: "Habilidades de personaje",
            subtitle: "Combinación por rol",
            minutes: 5,
            level: "Intermedio",
            points: [
                "Soporte: curación pasiva y reducción de daño",
                "Atacante: velocidad de recarga al bajar enemigo",
                "No mezcles dos habilidades con el mismo enfriamiento",
            ]
        ),
        Tutorial(
            id: "gloo",
            title: "Muro de hielo",
            subtitle: "Cubrir, revivir, rotar",
            minutes: 4,
            level: "Avanzado",
            points: [
                "Coloca el muro en diagonal, nunca plano de frente",
                "Rompe un lado para crear una ventana de disparo",
                "Dos muros y rotas a la zona segura",
            ]
        ),
        Tutorial(
            id: "economia",
            title: "Economía de diamantes",
            subtitle: "Gastar sin arruinarte",
            minutes: 3,
            level: "Esencial",
            points: [
                "Guarda el pase hasta la semana 3 de temporada",
                "Nunca compres cajas sueltas, sí bundles de evento",
                "Recompensas diarias primero, luego ruleta",
            ]
        ),
        Tutorial(
            id: "audifonos",
            title: "Audio posicional",
            subtitle: "Escuchar antes de ver",
            minutes: 5,
            level: "Avanzado",
            points: [
                "Sube medios, baja graves, corta por debajo de 60 Hz",
                "Pisadas en madera suenan más agudas que en arena",
                "Desactiva música del juego en partida",
            ]
        ),
    ]

    static let news: [NewsItem] = [
        NewsItem(
            id: "drop-04",
            tag: "DROP 04",
            title: "MATRIX v2.0",
            body: "Nuevo motor de licencias firmado, verificación de integridad del binario y afinado de la cadencia de stats. El panel ahora responde en menos de un segundo.",
            date: "11 DIC 2026"
        ),
        NewsItem(
            id: "temporada",
            tag: "SERVICIO",
            title: "Rangos de temporada actualizados",
            body: "Emblemas de Bronce a Heroico renovados a 256 px con transparencia real. El cálculo de puntos ahora respeta el rango máximo de la temporada.",
            date: "07 DIC 2026"
        ),
        NewsItem(
            id: "seguridad",
            tag: "SEGURIDAD",
            title: "Firma Ed25519 en cada token",
            body: "Las licencias dejan de ser texto plano. Cada token va firmado y ligado al identificador de hardware del dispositivo.",
            date: "02 DIC 2026"
        ),
        NewsItem(
            id: "atajos",
            tag: "ATAJOS",
            title: "Instalación por Atajos",
            body: "Flujo oficial: descarga el perfil, acepta la instalación y abre MATRIX desde el icono. Sin perfiles de terceros.",
            date: "28 NOV 2026"
        ),
    ]

    /// Only the channel the owner actually runs. Everything else that used
    /// this name was made up.
    static let socials: [SocialLink] = [
        SocialLink(id: "discord", label: "Discord", handle: "discord.gg/yMFt4Bm6y", glyph: "bubble",
                   url: "https://discord.gg/yMFt4Bm6y"),
        SocialLink(id: "tiktok-raiden", label: "TikTok · Raiden", handle: "@raiden.hack", glyph: "music",
                   url: "https://www.tiktok.com/@raiden.hack"),
        SocialLink(id: "tiktok-cxrajito", label: "TikTok · Cxrajito", handle: "@cxrajito2.0", glyph: "music",
                   url: "https://www.tiktok.com/@cxrajito2.0"),
    ]
}
