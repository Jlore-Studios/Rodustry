# one.sh name units [env...]
cd /home/user/Rodustry; . tools/env.sh; n=$1; u=$2; shift 2
env UNITS=$u MODE=campaign OWNERS=Ana WINDOW=911x416 LATE=1 FPS=${FPS:-36} FRAME=1 "$@" timeout 110 sh tools/play/run.sh ${SCRIPT:-tools/crowds/battle.txt} > build/$n.txt 2>&1
