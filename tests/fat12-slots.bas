10 open15,8,15,"u0>m2":gosub500
20 open2,8,2,"long name1.txt,w":gosub500:close2
30 open2,8,2,"MixEd.txt,w":print#2,"a";:close2:gosub500
40 open2,8,2,"extra,w":gosub500:close2
45 print#15,"r:replace me.txt=f005":gosub500
50 print#15,"s:mixed.txt":gosub500
60 open2,8,2,"one,w":close2:gosub500
70 open2,8,2,"Two.txt,w":gosub500:close2
80 open2,8,2,"two,w":close2:gosub500
90 print#15,"s:f000":gosub500
100 print#15,"s:f002":gosub500
110 open2,8,2,"MixEd.txt,w":gosub500:close2
120 print#15,"s:f001":gosub500
130 open2,8,2,"long name1.txt,w":print#2,"b";:close2:gosub500
132 print#15,"cd:sub":gosub500
134 open2,8,2,"long name1.txt,w":print#2,"c";:close2:gosub500
136 print#15,"cd/":gosub500
140 close15:sys49155
500 input#15,e,m$,t,s:poke16384+i,e:i=i+1:return
