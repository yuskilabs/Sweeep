import Foundation
import AppKit
import CryptoKit
import SwiftUI

/// Un archivo repetido.
struct Copia: Identifiable, Hashable {
    let ruta: String
    let modificado: Date
    let creado: Date
    var clon: UInt64 = 0        // las copias hechas en el Finder comparten este número y el mismo espacio en el disco
    var id: String { ruta }
}

/// Archivos con exactamente el mismo contenido.
struct GrupoDuplicados: Identifiable {
    let id: String          // huella SHA-256
    let tamano: Int64
    var copias: [Copia]     // la primera es la que conviene conservar
    /// Espacio que se gana al dejar una sola copia. Los clones de APFS no ocupan más que uno.
    var sobra: Int64 {
        let sueltas = copias.filter { $0.clon == 0 }.count, clones = Set(copias.map(\.clon).filter { $0 != 0 }).count
        return tamano * Int64(max(sueltas + clones - 1, 0))
    }
}

/// Busca archivos idénticos comparando su contenido, no su nombre. Solo lee.
final class BuscadorDuplicados {
    static let minimo: Int64 = 1_000_000
    static let home = FileManager.default.homeDirectoryForCurrentUser.path
    static var carpetasNormales: [String] { ["Desktop", "Documents", "Downloads", "Movies", "Music", "Pictures"].map { home + "/" + $0 } }

    private let candado = NSLock()
    private var _cancelado = false
    func cancelar() { candado.lock(); _cancelado = true; candado.unlock() }
    var cancelado: Bool { candado.lock(); defer { candado.unlock() }; return _cancelado }

    /// Se llama fuera del hilo principal. nil si se cancela.
    func buscar(_ carpetas: [String], avance: (String) -> Void) -> [GrupoDuplicados]? {
        var porTamano: [Int64: [Copia]] = [:]
        var enlaces = Set<String>()
        var n = 0
        let claves: Set<URLResourceKey> = [.isRegularFileKey, .fileSizeKey, .contentModificationDateKey, .creationDateKey, .isPackageKey, .isDirectoryKey]
        for c in carpetas {
            guard let en = FileManager.default.enumerator(at: URL(fileURLWithPath: c), includingPropertiesForKeys: Array(claves),
                                                          options: [.skipsHiddenFiles], errorHandler: { _, _ in true }) else { continue }
            for case let u as URL in en {
                if cancelado { return nil }
                n += 1
                if n % 2000 == 0 { avance("\(n.formatted()) archivos revisados") }
                guard let v = try? u.resourceValues(forKeys: claves) else { continue }
                if v.isDirectory == true {
                    // Dentro de fototecas, proyectos y apps las copias son cosa suya. Lo descargable de la nube no se baja.
                    if v.isPackage == true || AnalisisEspacio.paquetes.contains(u.pathExtension.lowercased()) || ["node_modules", "Library"].contains(u.lastPathComponent)
                        || Self.enNube(u.path) || Ajustes.shared.estaExcluido(u.path) { en.skipDescendants() }
                    continue
                }
                guard v.isRegularFile == true, let t = v.fileSize, Int64(t) >= Self.minimo else { continue }
                var s = stat()
                guard lstat(u.path, &s) == 0, s.st_flags & 0x4000_0000 == 0 else { continue }
                if AnalisisEspacio.intocable(u.path) != nil || Ajustes.shared.estaExcluido(u.path) { continue }
                // Dos nombres del mismo archivo (enlace duro) no ocupan el doble.
                guard enlaces.insert("\(s.st_dev)/\(s.st_ino)").inserted else { continue }
                porTamano[Int64(t), default: []].append(Copia(ruta: u.path, modificado: v.contentModificationDate ?? .distantPast,
                                                              creado: v.creationDate ?? .distantPast))
            }
        }

        // Primero el tamaño, luego el principio y el final, y al final todo el contenido: así se leen enteros muy pocos.
        var candidatos: [(Int64, [Copia])] = []
        for (t, l) in porTamano where l.count > 1 {
            for (_, g) in Dictionary(grouping: l, by: { Self.muestra($0.ruta, t) ?? "?" + $0.ruta }) where g.count > 1 { candidatos.append((t, g)) }
            if cancelado { return nil }
        }
        candidatos.sort { $0.0 > $1.0 }
        let total = candidatos.reduce(Int64(0)) { $0 + $1.0 * Int64($1.1.count) }
        var leido: Int64 = 0
        var res: [GrupoDuplicados] = []
        for (t, l) in candidatos {
            var porHuella: [String: [Copia]] = [:]
            for c in l {
                if cancelado { return nil }
                avance("Comparando \(Formato.tamano(leido)) de \(Formato.tamano(total))")
                if let h = huella(c.ruta) { porHuella[h, default: []].append(c) }
                leido += t
            }
            for (h, g) in porHuella where g.count > 1 {
                res.append(GrupoDuplicados(id: h, tamano: t, copias: g.map { var c = $0; c.clon = Self.clon($0.ruta); return c }.sorted(by: Self.mejor)))
            }
        }
        return cancelado ? nil : res.sorted { $0.sobra > $1.sobra }
    }

    static func enNube(_ ruta: String) -> Bool {
        var s = stat()
        return lstat(ruta, &s) == 0 && s.st_flags & 0x4000_0000 != 0
    }

    /// Identificador de clon de APFS; 0 si el disco no lo da.
    static func clon(_ ruta: String) -> UInt64 {
        var l = attrlist()
        l.bitmapcount = u_short(ATTR_BIT_MAP_COUNT)
        l.forkattr = attrgroup_t(ATTR_CMNEXT_CLONEID)
        var b = [UInt8](repeating: 0, count: 64)
        guard getattrlist(ruta, &l, &b, b.count, UInt32(FSOPT_ATTR_CMN_EXTENDED)) == 0 else { return 0 }
        return b.withUnsafeBytes { p in
            p.loadUnaligned(as: UInt32.self) >= 12 ? p.loadUnaligned(fromByteOffset: 4, as: UInt64.self) : 0
        }
    }

    /// Cuál conservar: la que no parece una copia, fuera de Descargas, y la más antigua.
    static func mejor(_ a: Copia, _ b: Copia) -> Bool {
        let pa = puntos(a), pb = puntos(b)
        if pa != pb { return pa < pb }
        if a.creado != b.creado { return a.creado < b.creado }
        return a.ruta < b.ruta
    }

    private static func puntos(_ c: Copia) -> Int {
        let nombre = ((c.ruta as NSString).lastPathComponent as NSString).deletingPathExtension.lowercased()
        var p = 0
        if nombre.range(of: #"( copia| copy|\(\d+\)| \d)( \d+)?$"#, options: .regularExpression) != nil { p += 2 }
        if c.ruta.hasPrefix(home + "/Downloads/") { p += 1 }
        return p
    }

    private static func muestra(_ ruta: String, _ t: Int64) -> String? {
        guard let f = FileHandle(forReadingAtPath: ruta) else { return nil }
        defer { try? f.close() }
        guard let a = try? f.read(upToCount: 65536) else { return nil }
        var h = SHA256()
        h.update(data: a)
        if t > 131072, (try? f.seek(toOffset: UInt64(t - 65536))) != nil, let b = try? f.read(upToCount: 65536) { h.update(data: b) }
        return h.finalize().map { String(format: "%02x", $0) }.joined()
    }

    private func huella(_ ruta: String) -> String? {
        guard let f = FileHandle(forReadingAtPath: ruta) else { return nil }
        defer { try? f.close() }
        var h = SHA256()
        while true {
            if cancelado { return nil }
            var fin = false, mal = false
            autoreleasepool {
                do {
                    if let d = try f.read(upToCount: 4 << 20), !d.isEmpty { h.update(data: d) } else { fin = true }
                } catch { mal = true }
            }
            if mal { return nil }
            if fin { break }
        }
        return h.finalize().map { String(format: "%02x", $0) }.joined()
    }
}

final class DuplicadosStore: ObservableObject {
    static let shared = DuplicadosStore()
    @Published var grupos: [GrupoDuplicados] = []
    @Published var marcados: Set<String> = []
    @Published var buscando = false
    @Published var buscado = false
    @Published var avance = ""
    @Published var carpeta: String?         // nil: las carpetas normales del usuario
    private var tarea: BuscadorDuplicados?

    func buscar() {
        tarea?.cancelar()
        let t = BuscadorDuplicados()
        tarea = t
        buscando = true; grupos = []; marcados = []; avance = ""
        let carpetas = carpeta.map { [$0] } ?? BuscadorDuplicados.carpetasNormales
        DispatchQueue.global(qos: .userInitiated).async {
            let r = t.buscar(carpetas) { s in DispatchQueue.main.async { if self.tarea === t { self.avance = s } } }
            Log.write("duplicados: \(r?.count ?? -1) grupos")
            DispatchQueue.main.async {
                guard self.tarea === t else { return }
                self.grupos = r ?? []
                self.buscado = r != nil
                self.buscando = false
            }
        }
    }

    func cancelar() { tarea?.cancelar(); tarea = nil; buscando = false }

    func elegirCarpeta() {
        let p = NSOpenPanel()
        p.canChooseFiles = false
        p.canChooseDirectories = true
        p.prompt = "Buscar"
        p.message = "Elige la carpeta donde buscar archivos repetidos"
        if p.runModal() == .OK, let u = p.url { carpeta = u.path; buscar() }
    }

    /// Siempre tiene que quedar una copia sin marcar.
    func puedeMarcar(_ c: Copia, _ g: GrupoDuplicados) -> Bool {
        marcados.contains(c.ruta) || g.copias.contains { $0.ruta != c.ruta && !marcados.contains($0.ruta) }
    }

    func marcar(_ c: Copia, _ g: GrupoDuplicados, _ v: Bool) {
        if v { if puedeMarcar(c, g) { marcados.insert(c.ruta) } } else { marcados.remove(c.ruta) }
    }

    /// Marca todas menos la que conviene conservar.
    func marcarCopias(_ lista: [GrupoDuplicados]) {
        for g in lista {
            marcados.remove(g.copias[0].ruta)
            for c in g.copias.dropFirst() { marcados.insert(c.ruta) }
        }
    }

    /// Lo marcado, siempre que en su grupo quede una copia.
    var restos: [Resto] {
        grupos.flatMap { g -> [Resto] in
            let marcadas = g.copias.filter { marcados.contains($0.ruta) }
            guard marcadas.count < g.copias.count else { return [] }
            return marcadas.map { c in
                var r = Resto(url: URL(fileURLWithPath: c.ruta), categoria: .otros, confianza: .seguro, motivo: "Archivo repetido")
                r.tamano = g.tamano
                r.requiereAdmin = Buscador.requiereAdmin(r.url)
                return r
            }
        }
    }

    /// Justo antes de borrar: si una copia o la que se conserva ha cambiado o ya no está, no se toca.
    func separar(_ sel: [Resto]) -> (bien: [Resto], cambiados: [Resto]) {
        var vale = Set<String>()
        for g in grupos where g.copias.contains(where: { !marcados.contains($0.ruta) && sigueIgual($0, g) }) {
            for c in g.copias where marcados.contains(c.ruta) && sigueIgual(c, g) { vale.insert(c.ruta) }
        }
        return (sel.filter { vale.contains($0.id) }, sel.filter { !vale.contains($0.id) })
    }

    private func sigueIgual(_ c: Copia, _ g: GrupoDuplicados) -> Bool {
        guard let a = try? FileManager.default.attributesOfItem(atPath: c.ruta) else { return false }
        return (a[.size] as? NSNumber)?.int64Value == g.tamano
            && abs(((a[.modificationDate] as? Date) ?? .distantPast).timeIntervalSince(c.modificado)) < 1
    }

    func quitar(_ rutas: Set<String>) {
        for i in grupos.indices { grupos[i].copias.removeAll { rutas.contains($0.ruta) } }
        grupos.removeAll { $0.copias.count < 2 }
        marcados.subtract(rutas)
    }
}

struct ListaDuplicados: View {
    @EnvironmentObject var store: Store
    @ObservedObject var dup = DuplicadosStore.shared

    var body: some View {
        if dup.buscando {
            VStack(spacing: 12) {
                Spacer()
                ProgressView()
                Text("Buscando archivos repetidos…").foregroundStyle(.secondary)
                Text(dup.avance).font(.caption).foregroundStyle(.secondary).monospacedDigit()
                Button("Cancelar") { dup.cancelar() }
                Spacer()
            }
            .frame(maxWidth: .infinity)
        } else if !dup.buscado {
            VStack(spacing: 12) {
                Spacer()
                Image(systemName: "doc.on.doc").font(.system(size: 46)).foregroundStyle(.secondary)
                Text("Busca archivos idénticos, aunque tengan otro nombre.").foregroundStyle(.secondary)
                Text("Se miran Escritorio, Documentos, Descargas, Películas, Música e Imágenes. No se entra en la fototeca ni se descarga nada de la nube.")
                    .font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 460)
                HStack {
                    Button("Buscar repetidos") { dup.carpeta = nil; dup.buscar() }.buttonStyle(.borderedProminent)
                    Button("Elegir carpeta…") { dup.elegirCarpeta() }
                }
                Spacer()
            }
            .frame(maxWidth: .infinity)
        } else {
            HStack {
                Text(dup.grupos.isEmpty ? "No hay archivos repetidos de más de 1 MB."
                     : "\(dup.grupos.count) \(dup.grupos.count == 1 ? "archivo repetido" : "archivos repetidos") · sobran \(Formato.tamano(dup.grupos.reduce(0) { $0 + $1.sobra }))")
                    .font(.callout).foregroundStyle(.secondary)
                Spacer()
                Button("Marcar todas las copias") { dup.marcarCopias(dup.grupos) }
                    .disabled(dup.grupos.isEmpty)
                    .help("Deja sin marcar una de cada grupo: la que no parece una copia o la más antigua")
                Button("Volver a buscar") { dup.buscar() }
                Button("Elegir carpeta…") { dup.elegirCarpeta() }
            }
            .controlSize(.small)
            .padding(.horizontal, 16)
            .padding(.vertical, 6)
            Divider()
            List {
                ForEach(dup.grupos) { g in
                    Section {
                        ForEach(g.copias) { c in fila(c, g) }
                    } header: {
                        HStack {
                            Text("\(g.copias.count) copias de \(Formato.tamano(g.tamano))")
                            Spacer()
                            Button("Marcar copias") { dup.marcarCopias([g]) }.buttonStyle(.borderless).font(.caption)
                            Text(g.sobra == 0 ? "Comparten espacio" : "Sobran \(Formato.tamano(g.sobra))").monospacedDigit()
                                .help(g.sobra == 0 ? "Son copias hechas en el Finder: macOS guarda el contenido una sola vez, así que quitarlas no libera espacio" : "")
                        }
                    }
                }
            }
            .listStyle(.inset)
        }
    }

    func fila(_ c: Copia, _ g: GrupoDuplicados) -> some View {
        let url = URL(fileURLWithPath: c.ruta)
        let puede = dup.puedeMarcar(c, g)
        return HStack(spacing: 10) {
            Toggle("", isOn: Binding(get: { dup.marcados.contains(c.ruta) }, set: { dup.marcar(c, g, $0) }))
                .labelsHidden().toggleStyle(.checkbox).disabled(!puede)
                .help(puede ? "" : "Tiene que quedar al menos una copia")
            Image(nsImage: store.icono(url)).resizable().frame(width: 20, height: 20)
            VStack(alignment: .leading, spacing: 2) {
                Text(url.lastPathComponent).lineLimit(1).truncationMode(.middle)
                Text("\(Formato.ruta(url.deletingLastPathComponent())) · cambiado \(Formato.relativa.localizedString(for: c.modificado, relativeTo: Date()))")
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
            }
            Spacer(minLength: 8)
            if c.ruta == g.copias[0].ruta && !dup.marcados.contains(c.ruta) {
                Text("Conservar").font(.caption2.weight(.semibold)).foregroundColor(.green)
            }
            Button { NSWorkspace.shared.activateFileViewerSelecting([url]) } label: { Image(systemName: "magnifyingglass") }
                .buttonStyle(.borderless).help("Mostrar en el Finder")
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { store.vistaRapida = url }
    }
}
