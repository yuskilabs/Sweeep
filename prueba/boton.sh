# Los Mac de GitHub pueden tener «Reducir movimiento»: aquí se prueba con movimiento
sed -i '' 's/paused: !girando || quieto/paused: !girando/; s/\.degrees(quieto ? 0 : giro/.degrees(false ? 0 : giro/' /tmp/S/VistaResumen.swift; grep -c 'false ? 0 : giro' /tmp/S/VistaResumen.swift
