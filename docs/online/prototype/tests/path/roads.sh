s=$1 r=$2; C='[6,14]'; case $s in *trade) C='[2,5]';; esac
case $r in ms300) W='{"delay":150,"jitter":30}';; ms600) W='{"delay":300,"jitter":60}';; cut) W='{"delay":150,"jitter":30,"cut":'$C',"down":1.5}';; hole) W='{"delay":150,"jitter":30,"hole":true,"cut":'$C',"down":2}';; stall) W='{"delay":150,"jitter":30,"stall":[4,8,2]}';; esac
WAN=$W ./cloud.sh $s c-$s-$r 2>&1
