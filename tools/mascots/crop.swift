import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

let args = CommandLine.arguments
let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: args[1]) as CFURL, nil)!
let img = CGImageSourceCreateImageAtIndex(src, 0, nil)!
let W = img.width, H = img.height
var px = [UInt8](repeating: 0, count: W*H)
let gray = CGColorSpaceCreateDeviceGray()
let ctx = CGContext(data: &px, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W, space: gray, bitmapInfo: 0)!
ctx.draw(img, in: CGRect(x: 0, y: 0, width: W, height: H))
// dark = ink; dilate by r so strokes of one animal join
let dark = px.map { $0 < 160 }
let r = 4
var dil = [Bool](repeating: false, count: W*H)
for y in 0..<H { for x in 0..<W where dark[y*W+x] {
  for dy in -r...r { for dx in -r...r { let nx = x+dx, ny = y+dy
    if nx>=0 && ny>=0 && nx<W && ny<H { dil[ny*W+nx] = true } } } } }
var label = [Int](repeating: -1, count: W*H)
var comps: [(minx:Int,miny:Int,maxx:Int,maxy:Int,sx:Int,sy:Int,n:Int)] = []
for s in 0..<(W*H) where dil[s] && label[s] < 0 {
  let id = comps.count; var st = [s]; label[s] = id
  var c = (minx:W,miny:H,maxx:0,maxy:0,sx:0,sy:0,n:0)
  while let p = st.popLast() {
    let x = p % W, y = p / W
    c.minx = min(c.minx,x); c.maxx = max(c.maxx,x); c.miny = min(c.miny,y); c.maxy = max(c.maxy,y)
    if dark[p] { c.sx += x; c.sy += y; c.n += 1 }
    for (dx,dy) in [(1,0),(-1,0),(0,1),(0,-1)] { let nx = x+dx, ny = y+dy
      if nx>=0 && ny>=0 && nx<W && ny<H { let q = ny*W+nx; if dil[q] && label[q] < 0 { label[q] = id; st.append(q) } } }
  }
  comps.append(c)
}
let names = args[2].split(separator: ",").map(String.init)
let cw = Double(W)/3, ch = Double(H)/3
for (i, name) in names.enumerated() {
  let col = i % 3, row = i / 3
  let mine = comps.indices.filter { j in let c = comps[j]; guard c.n > 0 else { return false }
    let cx = Double(c.sx)/Double(c.n), cy = Double(c.sy)/Double(c.n)
    return Int(cx/cw) == col && Int(cy/ch) == row }
  let set = Set(mine)
  var minx = W, miny = H, maxx = 0, maxy = 0
  for j in mine { let c = comps[j]; minx = min(minx,c.minx); miny = min(miny,c.miny); maxx = max(maxx,c.maxx); maxy = max(maxy,c.maxy) }
  let pad = 16
  let bw = maxx-minx+1, bh = maxy-miny+1, side = max(bw,bh) + 2*pad
  var out = [UInt8](repeating: 255, count: side*side)
  let ox = (side-bw)/2 - minx, oy = (side-bh)/2 - miny
  for y in miny...maxy { for x in minx...maxx { let p = y*W+x
    if label[p] >= 0 && set.contains(label[p]) { out[(y+oy)*side + (x+ox)] = px[p] } } }
  let o = CGContext(data: &out, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side, space: gray, bitmapInfo: 0)!
  let dst = CGImageDestinationCreateWithURL(URL(fileURLWithPath: "\(name).png") as CFURL, UTType.png.identifier as CFString, 1, nil)!
  CGImageDestinationAddImage(dst, o.makeImage()!, nil); CGImageDestinationFinalize(dst)
  print(name, side, mine.count)
}
