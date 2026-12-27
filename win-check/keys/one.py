import re,subprocess,sys
s=open("win-check/keys/counter.py").read()
s=s.replace("\nbad=[n for n","\nCASES=[c for c in CASES if c[0] in sys.argv[1:]]\nassert CASES\nbad=[n for n",1)
exec(compile(s,"counter","exec"))
