# Third-party assets in this folder

| Folder | Source | Licence |
|---|---|---|
| `People/` | Microsoft Rocketbox Avatar Library (converted meshes, textures and motions, including the children, soldiers and horses) | MIT, below |
| `People/*.wsw`, `People/*.wsa`, `People/dance.bin` | Movements at work, in the dance and of the fallen, made from recordings of the CMU Graphics Lab Motion Capture Database (mocap.cs.cmu.edu; BVH conversion by Bruce Hahne) | Free for any use, no restrictions. The data was obtained from mocap.cs.cmu.edu; the database was created with funding from NSF EIA-0196217 |
| `../Portraits/` | Portraits and full figures rendered by WorldSim from Microsoft Rocketbox avatars (reshaped faces, WorldSim's own clothes) | MIT, below |
| `../Portraits/Photos/` | Photographic pictures of the same people, generated with Z-Image Turbo (Tongyi-MAI) | Model under Apache 2.0 |
| `bodies.bin`, `skin_male.jpg`, `skin_female.jpg` | MakeHuman base mesh, targets, weights and skins (fitted, smoothed and reduced) | CC0 1.0 |
| `Surfaces/` | Poly Haven scanned materials (resized and packed) | CC0 1.0 |
| `Sounds/` | USC Cinema sound effects collections (Red Library and SSE Library) on the Internet Archive, cut, levelled and looped; the file behind every sound is named in `Sounds/index.json` | CC0 1.0 |
| `Leaves/` | ambientCG leaf scans (composed into foliage cards) | CC0 1.0 |

`vehicles.bin` (cars, lorries, buses and aircraft) is WorldSim's own work, made by `scripts/assets/vehicles`; no real make or airline is copied.
`City.metal` and the combat motions (`People/*.wsa`, made by `scripts/assets/build_soldiers.py` from the
Rocketbox skeletons and walk cycles) are part of WorldSim, as are all period clothes, weapons, vehicles, ships and aircraft.

## Microsoft Rocketbox Avatar Library

MIT License

Copyright (c) Microsoft Corporation.

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
