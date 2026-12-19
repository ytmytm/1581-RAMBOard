10 open15,8,15,"u0>m2":gosub100
20 sys49155:print#15,"n0:wrong":gosub100
30 sys49155:print#15,"i":gosub100
40 sys49155:open2,8,2,"$":gosub100:close2
50 print#15,"n:wrong":gosub100
55 sys49155:print#15,"n:stale":gosub100
60 close15:sys49155
100 input#15,e,m$,t,s:poke16384+i,e:i=i+1:return
