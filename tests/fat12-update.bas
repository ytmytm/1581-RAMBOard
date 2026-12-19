10 open15,8,15,"u0>m2"
20 open2,8,2,"data.prg,s,a"
30 print#2,"!";:a=255:b=3:c=0:gosub500
40 get#2,a$:gosub510
50 open3,8,3,"paper.pdf,r"
60 print#2,"xyz";:get#3,b$:get#2,a$:gosub510
70 a=0:b=4:gosub500:get#2,a$:gosub510
80 a=255:b=255:gosub500:print#2,"abcd";
90 a=0:b=0:c=1:gosub500:get#2,a$:gosub510
100 a=112:b=17:gosub500:get#2,a$:poke16404,st:gosub510
110 print#2,"+";:a=114:gosub500:print#2,"end";
120 a=255:b=255:c=255:gosub500:print#2,".";:close3:close2
130 open2,8,2,"shared name ex#1,r":get#2,a$:gosub510:close2
140 open2,8,2,"shared name ex#2,r":get#2,a$:gosub510:close2
150 open2,8,2,"shared name ex#1,a":print#2,"1";:close2
160 print#15,"r:pc rename.txt=shared name ex#2":gosub520
170 print#15,"md:My Directory":gosub520
180 print#15,"cd:my directory":gosub520
190 open2,8,2,"long file 01.prg,s,w":print#2,"abc";:close2
200 open2,8,2,"long file 01.prg,s,a":print#2,"def";:close2
210 print#15,"r:Long File 02.prg=long file 01.prg":gosub520
220 open2,8,2,"long file 02.prg,s,r":get#2,a$:gosub510:close2
230 open2,8,2,"another file,w":print#2,"abc":close2
240 print#15,"s:another file":gosub520
250 print#15,"md:temporary dir":gosub520
260 print#15,"rd:temporary dir":gosub520
270 print#15,"cd:.."
280 open2,8,2,"aaaaaa"+chr$(126)+"1.txt,r":get#2,a$:gosub510:close2
290 print#15,"s:aaaaaaaaaaaaaa#2":gosub520
300 open2,8,2,"paper.pdf,a":a=1:b=0:c=0:gosub500
310 get#2,a$:gosub510:close2
320 open2,8,2,"fill0,a":print#2,"tail";:a=255:b=3:gosub500
330 print#2,"123456";:close2
340 open2,8,2,"fill1,a":a=255:b=1:gosub500
350 print#2,"pq";:close2
360 open2,8,2,"MixEd.Bin,w":print#2,"m";:close2
370 open2,8,2,"mIXeD.bIN,r":get#2,a$:gosub510:close2
380 open2,8,2,"plain.TXT,w":close2
390 open2,8,2,"data.prg,s,m":gosub520
400 get#2,a$:gosub510:print#2,"u";
410 p$="p"+chr$(2):z$=chr$(0)
420 print#15,p$chr$(13);:gosub530
430 print#15,p$z$chr$(4);:gosub530
440 print#15,p$chr$(255)chr$(255)z$z$;:gosub530
450 print#15,p$z$z$z$chr$(1):gosub530
460 print#15,p$chr$(1)z$z$z$:gosub530:close2
470 open2,8,2,"plain.txt,m":gosub520:print#2,"n";:close2
480 close15:sys49155
500 print#15,"p"chr$(2)chr$(a)chr$(b)chr$(c):goto520
510 poke16384+i,asc(a$+chr$(0)):i=i+1:return
520 input#15,e,m$,x,y:poke16416+j,e:j=j+1:return
530 gosub520:get#2,a$:goto510
