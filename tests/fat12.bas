10 open15,8,15,"u0>m2"
15 gosub 300
20 print#15,"n:quick"
30 print#15,"md:games":print#15,"cd:games"
40 print#15,"md:temp":print#15,"rd:temp"
50 open2,8,2,"hello.seq,s,w":print#2,"old":close2
60 open3,8,3,"@0:hello.seq,s,w":print#3,"abc,42":close3
70 open4,8,4,"hello.seq,s,a":print#4,"more";:close4
80 open5,8,5,"hello.seq,s,r":input#5,a$,b:get#5,c$:close5
90 poke16384,len(a$):poke16385,b:poke16386,asc(c$)
100 open2,8,2,"empty,s,w":close2
110 open2,8,2,"empty,s,r":get#2,e$:poke16387,st:poke16388,len(e$):close2
120 open2,8,2,"src,s,w"
130 for i=1 to 55:print#2,"0123456789";:next:close2
140 open2,8,2,"src,s,r":open3,8,3,"copy,s,w"
150 for i=1 to 550:get#2,a$:print#3,a$;:next
160 close3:close2
170 open2,8,2,"copy,s,a":print#2,"end";:close2
180 open2,8,2,"copy,s,r":open3,8,3,"hello.seq,s,r"
190 get#2,a$:get#3,b$:get#2,c$:get#3,d$
200 poke16389,asc(a$):poke16390,asc(b$):poke16391,asc(c$):poke16392,asc(d$)
210 close2:close3
220 print#15,"cd:..":print#15,"rd:games"
230 input#15,e,m$,a,b:poke16393,e
240 close15:sys49155
300 open2,8,2,"data.prg,s,r":open3,8,3,"paper.pdf,p,r"
310 for i=0 to 8:read a,b,c
320 print#15,"p"chr$(2)chr$(a)chr$(b)chr$(c)
330 input#15,e,m$,x,y:poke16410+i,e
340 get#2,a$:poke16420+i,st:poke16400+i,asc(a$+chr$(0))
350 get#3,b$:poke16430+i,asc(b$+chr$(0)):next
360 print#15,"p"chr$(98)chr$(1)chr$(0)chr$(0);
370 get#2,a$:poke16440,asc(a$+chr$(0))
380 close2:close3:return
390 data 255,1,0,0,2,0,0,4,0,13,0,1,111,17,1,0,0,0,11,13,0,112,17,1,255,255,255
