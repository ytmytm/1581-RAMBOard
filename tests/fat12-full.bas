10 rem verify marker
20 open15,8,15,"u0>m2":gosub500
30 a$="0123456789abcdef"
40 open2,8,2,"@0:keep,w":gosub400
50 print#2,"!";:close2:gosub500
60 open2,8,2,"last,w":gosub400:close2:gosub500
70 open2,8,2,"last,a":print#2,"!";:close2:gosub500
80 open2,8,2,"extra,w":print#2,"!";:close2:gosub500
82 save"nospace.prg",8:gosub500
84 open2,8,2,"Long File.txt,w":print#2,"!";:close2:gosub500
90 print#15,"md:more":gosub500
92 print#15,"cd:sub":gosub500
94 open2,8,2,"new,w":gosub500:close2
96 print#15,"cd/":gosub500
100 open2,8,2,"last,m":print#2,"x";:close2:gosub500
105 open2,8,2,"last,r":get#2,b$:poke16401,asc(b$):close2
110 print#15,"s:last":gosub500
120 save"check.prg",8:gosub500
130 verify"check.prg",8:verify"check.prg",8,1:poke16400,1
140 poke2055,42:verify"check.prg",8
150 poke16400,2:sys49155
400 for j=1 to 64:print#2,a$;:next:return
500 input#15,e,m$,t,s:poke16384+i,e:i=i+1:return
