import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct ContentView: View {
    @EnvironmentObject var store: Store

    var body: some View {
        HStack(spacing: 0) {
            MenuLateral()
            Divider()
            if store.modo == .apps {
                ColumnaApps()
                Divider()
            }
            VStack(spacing: 0) {
                if !store.accesoTotal { AvisoAcceso() }
                Group {
                    switch store.modo {
                    case .resumen: VistaResumen()
                    case .apps: DetalleApp()
                    case .huerfanos: VistaHuerfanos()
                    case .limpieza: VistaLimpieza()
                    case .arranque: VistaArranque()
                    case .espacio: VistaEspacio()
                    case .actualizaciones: VistaNovedades()
                    case .extensiones: VistaExtensiones()
                    case .historial: VistaHistorial()
                    }
                }
                .transition(.opacity)
            }
            .frame(minWidth: 580, maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(nsColor: .windowBackgroundColor))
        }
        .animation(.easeOut(duration: 0.16), value: store.modo)
        .ignoresSafeArea(.container, edges: .top)
        .onDrop(of: [UTType.fileURL], isTargeted: nil) { providers in
            store.recibirArrastre(providers)
        }
        .confirmationDialog(store.tituloConfirmacion,
                            isPresented: $store.confirmando,
                            titleVisibility: .visible) {
            Button(store.accion == .restablecer && store.modo == .apps ? "Restablecer" : "Mover a la Papelera",
                   role: .destructive) { store.borrarConfirmado() }
            if store.ofrecerCopia {
                // La hoja no puede salir hasta que se cierre este aviso.
                Button("Guardar antes una copia…") {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { CopiasStore.shared.prepararGuardar(luegoBorrar: true) }
                }
            }
            Button("Cancelar", role: .cancel) {}
        } message: {
            Text(store.textoConfirmacion)
        }
        .modifier(HojaCopias())
        .alert(store.mensaje?.titulo ?? "",
               isPresented: Binding(get: { store.mensaje != nil }, set: { if !$0 { store.mensaje = nil } })) {
            Button("Aceptar") { store.mensaje = nil }
        } message: {
            Text(store.mensaje?.texto ?? "")
        }
        .frame(minWidth: 1080, minHeight: 640)
    }
}

// MARK: - Menú lateral

struct MenuLateral: View {
    @EnvironmentObject var store: Store
    @ObservedObject var nov = NovedadesStore.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Marca()
                .padding(.horizontal, 6)
                .padding(.top, 38)          // deja sitio a los botones de la ventana
                .padding(.bottom, 12)
            fila(.resumen)
            grupo("Tus apps")
            fila(.apps, store.cargandoApps ? nil : "\(store.apps.count)")
            fila(.actualizaciones, nov.buscado && !nov.resultado.nuevas.isEmpty ? "\(nov.resultado.nuevas.count)" : nil, avisa: true)
            fila(.arranque, store.arranqueBuscado ? "\(store.arranque.filter(\.activo).count)" : nil)
            fila(.extensiones)
            grupo("Liberar espacio")
            fila(.limpieza, store.limpiezaBuscada && !store.buscandoLimpieza ? Formato.tamano(store.liberable(.limpieza)) : nil)
            fila(.huerfanos, store.huerfanosBuscados && !store.buscandoHuerfanos ? "\(store.huerfanos.filter { !$0.soloInfo }.count)" : nil)
            fila(.espacio)
            grupo("Registro")
            fila(.historial)
            Spacer(minLength: 12)
            TarjetaActualizacion()
            FilaMenu(titulo: "Ajustes", activo: false, accion: { VentanaAjustes.shared.mostrar() }) {
                Image(systemName: "gearshape.fill").foregroundStyle(.secondary).frame(width: 20)
            }
            .padding(.top, 8)
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 12)
        .frame(width: 224)
        .frame(maxHeight: .infinity)
        .background(FondoLateral())
    }

    private func fila(_ m: Store.Modo, _ dato: String? = nil, avisa: Bool = false) -> some View {
        let activo = store.modo == m
        return FilaMenu(titulo: m.rawValue, activo: activo, dato: dato, avisa: avisa, accion: { store.modo = m }) {
            Image(systemName: m.icono)
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(activo ? .white : .turquesa)
                .frame(width: 20)
        }
    }

    private func grupo(_ t: String) -> some View {
        Text(t).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            .padding(.horizontal, 9).padding(.top, 13).padding(.bottom, 4)
            .accessibilityAddTraits(.isHeader)
    }
}

/// Versión nueva de Sweeep, fija en el menú mientras no se instale.
struct TarjetaActualizacion: View {
    @ObservedObject var act = Actualizador.shared
    @EnvironmentObject var store: Store

    var body: some View {
        if let v = act.versionNueva {
            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 9) {
                    Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 32, height: 32).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Sweeep \(v)").fontWeight(.semibold)
                        Text(act.instalando ? "Instalando…" : "Tienes la \(Actualizador.versionActual)").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                }
                Button { act.instalar(v) } label: {
                    HStack(spacing: 6) {
                        if act.instalando { ProgressView().controlSize(.mini) }
                        Text(act.instalando ? "Actualizando" : "Actualizar").fontWeight(.medium)
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(.turquesa)
                .disabled(act.instalando || store.borrando)
                .help("Descarga la versión nueva, comprueba su firma y vuelve a abrir Sweeep. La anterior va a la Papelera.")
            }
            .padding(11)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.turquesa.opacity(0.13)))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.turquesa.opacity(0.30)))
        }
    }
}

// MARK: - Columna de apps

struct ColumnaApps: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var ajustes: Ajustes   // el filtro depende del plazo de «sin usar»

    var body: some View {
        VStack(spacing: 0) {
            CampoBusqueda()
                .padding(.horizontal, 12)
                .padding(.top, Medidas.arriba)
                .padding(.bottom, 8)
            HStack(spacing: 6) {
                Menu {
                    Picker("Mostrar", selection: $store.filtro) {
                        ForEach(Store.Filtro.allCases) { f in Text(f.titulo).tag(f) }
                    }
                    .pickerStyle(.inline)
                } label: {
                    Text(store.filtro == .todas ? "\(store.appsFiltradas.count) \(store.appsFiltradas.count == 1 ? "app" : "apps")" : store.filtro.titulo)
                }
                .foregroundColor(store.filtro == .todas ? .secondary : .turquesa)
                .help("Filtrar: apps solo para Intel, sin usar o duplicadas")
                Spacer(minLength: 0)
                Menu {
                    Picker("Ordenar", selection: $store.orden) {
                        ForEach(Store.Orden.allCases) { o in Text(o.rawValue).tag(o) }
                    }
                    .pickerStyle(.inline)
                } label: {
                    Label(store.orden.rawValue, systemImage: "arrow.up.arrow.down")
                }
                .help("Ordenar la lista")
            }
            .menuStyle(.borderlessButton)
            .font(.callout)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 14)
            .padding(.bottom, 6)
            if store.cargandoApps {
                Buscando(texto: "Leyendo apps…")
            } else {
                List(selection: $store.seleccionadas) {
                    ForEach(store.appsFiltradas) { a in
                        FilaApp(app: a, orden: store.orden)
                            .tag(a.id)
                            .contextMenu {
                                Button("Mostrar en el Finder") { NSWorkspace.shared.activateFileViewerSelecting([a.url]) }
                            }
                    }
                }
                .listStyle(.inset)
                .scrollContentBackground(.hidden)
            }
            Text(store.completandoApps ? "Calculando tamaños y uso…"
                 : store.calculandoDatos && store.orden == .total ? "Calculando lo que ocupan los datos…"
                 : store.filtro != .todas ? store.resumenFiltro
                 : "⌘ clic para elegir varias. También puedes arrastrar apps aquí o al Dock.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
        }
        .frame(width: 274)
        .background(Color(nsColor: .windowBackgroundColor))
    }
}
