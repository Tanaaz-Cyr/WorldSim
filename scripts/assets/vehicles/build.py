"""Makes Resources/City/vehicles.bin: every car, lorry, bus and aircraft in three grades of detail. Needs only numpy.
   python -I scripts/assets/vehicles/build.py Resources/City/vehicles.bin"""
import os, sys, time, warnings; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__))); warnings.filterwarnings('ignore')
import cars, planes, pack
t = time.time(); M = [(n, [f(q) for q in range(3)]) for d in (cars.CARS, planes.PLANES) for n, f in d.items()]; print('%d models in %.0f s' % (len(M), time.time() - t)); n = pack.pack(M, sys.argv[1]); print('%.1f MB, %.0f s' % (n / 1e6, time.time() - t))
