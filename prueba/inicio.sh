#!/bin/bash
set -euo pipefail
sed -n '/^hacer()/,/^}/p' prueba/correcciones.sh > /tmp/h.sh; . /tmp/h.sh
hacer Doble com.prueba.doble; hacer Otra com.prueba.otra; mkdir -p "$HOME/Applications"; hacer Doble com.prueba.doble2 "" "$HOME/Applications"
