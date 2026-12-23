import SwiftUI
import AppKit

struct AjustesView: View {
    @EnvironmentObject var ajustes: Ajustes

    var body: some View {
        Form {
            Section {
                HStack {
                    Marca()
                    Spacer()
                    Text("Versión \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")")
                        .foregroundStyle(.secondary)
                }
            }

            Section("Finder") {
                Toggle(isOn: $ajustes.menuFinder) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Menú «Sweeep» al hacer clic derecho sobre una app")
                        Text("Con dos opciones: Desinstalar y Restablecer.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                if !ajustes.estadoMenuFinder.isEmpty {
                    HStack {
                        Text("Estado: \(ajustes.estadoMenuFinder)")
                            .font(.caption).foregroundStyle(.secondary)
                        Spacer()
                        Button("Abrir Ajustes del Sistema") {
                            if let u = URL(string: Sistema.ajustesExtensiones) { NSWorkspace.shared.open(u) }
                        }
                        .controlSize(.small)
                    }
                }
            }

            Section {
                ForEach(Apps.carpetasFijas.map(\.path), id: \.self) { ruta in
                    HStack {
                        Image(systemName: "folder").foregroundStyle(.secondary)
                        Text(Formato.ruta(URL(fileURLWithPath: ruta)))
                        Spacer()
                        Text("Siempre").font(.caption).foregroundStyle(.secondary)
                    }
                }
                ForEach(ajustes.carpetasApps, id: \.self) { ruta in
                    HStack {
                        Image(systemName: "folder").foregroundStyle(.secondary)
                        Text(Formato.ruta(URL(fileURLWithPath: ruta))).lineLimit(1).truncationMode(.middle)
                        if !FileManager.default.fileExists(atPath: ruta) {
                            Text("No disponible").font(.caption).foregroundColor(.orange)
                        }
                        Spacer()
                        Button {
                            ajustes.carpetasApps.removeAll { $0 == ruta }
                        } label: {
                            Image(systemName: "minus.circle.fill").foregroundStyle(.secondary)
                        }
                        .buttonStyle(.borderless)
                        .help("Dejar de buscar apps aquí (no borra nada)")
                    }
                }
                Button { ajustes.anadirCarpetasApps() } label: {
                    Label("Añadir carpeta…", systemImage: "plus")
                }
                Picker("Una app está «sin usar» si no la abres en", selection: $ajustes.mesesSinUso) {
                    ForEach(Ajustes.plazos, id: \.self) { m in Text(Ajustes.plazo(m)).tag(m) }
                }
            } header: {
                Text("Lista de apps")
            } footer: {
                Text("Se miran esas carpetas y sus subcarpetas directas. Si una está en un disco externo desconectado, los datos de sus apps no salen como huérfanos.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section("Al desinstalar") {
                Toggle("Quitar la app del Dock si estaba anclada", isOn: $ajustes.quitarDelDock)
                Toggle(isOn: $ajustes.forzarCierre) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Forzar el cierre si la app no se cierra")
                        Text("Si está apagado y la app pide guardar cambios, Sweeep espera 15 s y, si sigue abierta, no toca nada suyo. Si está encendido, la cierra a la fuerza a los 5 s y se pierde lo que no hayas guardado.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            }

            Section("Búsqueda de restos") {
                Toggle(isOn: $ajustes.usarHomebrew) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Usar las fichas de Homebrew")
                        Text("Rutas exactas que deja cada app conocida. Se descargan de formulae.brew.sh y se actualizan cada semana.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                if ajustes.usarHomebrew {
                    HStack {
                        if ajustes.actualizandoHomebrew {
                            ProgressView().controlSize(.small)
                            Text("Actualizando…").font(.caption).foregroundStyle(.secondary)
                        } else {
                            Text(ajustes.fechaHomebrew.map { "Actualizadas \(Formato.relativa.localizedString(for: $0, relativeTo: Date()))" } ?? "Todavía sin descargar")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Actualizar ahora") { Homebrew.cargar(forzar: true) }
                            .controlSize(.small)
                            .disabled(ajustes.actualizandoHomebrew)
                    }
                }
                Toggle(isOn: $ajustes.buscarEnRoot) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Buscar también en la Librería de root")
                        Text("Donde escriben algunos servicios del sistema. Pide la contraseña una vez cada vez que abres Sweeep.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                Toggle("Mostrar extensiones del sistema, de red y VPN de la app", isOn: $ajustes.mostrarSistema)
            }

            Section("Restos huérfanos") {
                Toggle("Permisos de privacidad de apps que ya no existen", isOn: $ajustes.huerfanosPermisos)
                Toggle(isOn: $ajustes.huerfanosInicio) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Ítems de inicio de apps que ya no existen")
                        Text("La primera vez macOS pedirá permiso para controlar «Eventos del Sistema».")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            }

            Section {
                if ajustes.exclusiones.isEmpty {
                    Text("Ninguna. Sweeep no tocará nunca lo que añadas aquí.")
                        .font(.callout).foregroundStyle(.secondary)
                } else {
                    ForEach(ajustes.exclusiones, id: \.self) { ruta in
                        HStack {
                            Image(systemName: "nosign").foregroundStyle(.secondary)
                            Text(Formato.ruta(URL(fileURLWithPath: ruta)))
                                .lineLimit(1).truncationMode(.middle)
                            Spacer()
                            Button {
                                ajustes.exclusiones.removeAll { $0 == ruta }
                            } label: {
                                Image(systemName: "minus.circle.fill").foregroundStyle(.secondary)
                            }
                            .buttonStyle(.borderless)
                            .help("Quitar de la lista")
                        }
                    }
                }
                Button {
                    ajustes.anadirExclusiones()
                } label: {
                    Label("Añadir carpeta o archivo…", systemImage: "plus")
                }
            } header: {
                Text("Exclusiones")
            } footer: {
                Text("Lo que esté dentro de estas carpetas no aparecerá nunca en la lista ni se moverá a la Papelera.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 560, height: 680)
        .onAppear {
            ajustes.aplicarMenuFinder()
            ajustes.fechaHomebrew = Homebrew.fecha
        }
    }
}
