#!/bin/bash
# Qué está haciendo Sweeep: final de la pila del hilo principal y lo nuestro en los demás hilos
sample Sweeep 1 -mayDie -file /tmp/muestra.txt >/dev/null 2>&1
sed -E 's/^ *[+!:| ]*//' /tmp/muestra.txt > /tmp/m.txt
echo "--- principal (final)"; awk '/main-thread/{f=1;next} /^[0-9]+ Thread_/{f=0} f' /tmp/m.txt | grep -nE "" | grep -E "in Sweeep|" | awk 'NR>0' | tail -70 | cut -c1-190
echo "--- nuestro en principal"; awk '/main-thread/{f=1;next} /^[0-9]+ Thread_/{f=0} f' /tmp/m.txt | grep "in Sweeep" | cut -c1-190
echo "--- otros hilos"; awk '/main-thread/{f=0;next} /^[0-9]+ Thread_/{f=1} /^Total number/{f=0} f' /tmp/m.txt | grep -E "Thread_|in Sweeep" | cut -c1-190 | head -60
echo "--- más frecuentes"; sed -n '/Sort by top of stack/,/Binary Images/p' /tmp/m.txt | head -20
