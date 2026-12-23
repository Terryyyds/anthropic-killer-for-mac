import AppKit
let path = CommandLine.arguments[1]
for size in [16,32,128,256,512] {
    for scale in 1...2 {
        let pixels = size * scale
        let bitmap = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:pixels,pixelsHigh:pixels,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        let factor = CGFloat(pixels)/1024
        NSGraphicsContext.current!.cgContext.scaleBy(x:factor,y:factor)
        let plate = NSBezierPath(roundedRect:NSRect(x:99,y:99,width:826,height:826),xRadius:190,yRadius:190)
        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowBlurRadius = 24*factor
        shadow.shadowOffset = NSSize(width:0,height:-14*factor)
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.25)
        shadow.set()
        NSColor.black.setFill()
        plate.fill()
        NSGraphicsContext.restoreGraphicsState()
        NSGradient(starting:NSColor(srgbRed:0.08,green:0.12,blue:0.18,alpha:1),ending:NSColor(srgbRed:0.21,green:0.32,blue:0.39,alpha:1))!.draw(in:plate,angle:75)
        let shield = NSBezierPath()
        shield.move(to:NSPoint(x:512,y:808))
        shield.line(to:NSPoint(x:768,y:710))
        shield.line(to:NSPoint(x:768,y:535))
        shield.curve(to:NSPoint(x:512,y:206),controlPoint1:NSPoint(x:768,y:375),controlPoint2:NSPoint(x:673,y:280))
        shield.curve(to:NSPoint(x:256,y:535),controlPoint1:NSPoint(x:351,y:280),controlPoint2:NSPoint(x:256,y:375))
        shield.line(to:NSPoint(x:256,y:710))
        shield.close()
        NSGradient(starting:NSColor(srgbRed:0.14,green:0.75,blue:0.55,alpha:1),ending:NSColor(srgbRed:0.58,green:1,blue:0.8,alpha:1))!.draw(in:shield,angle:80)
        let mark=NSBezierPath()
        mark.move(to:NSPoint(x:388,y:520))
        mark.line(to:NSPoint(x:478,y:429))
        mark.line(to:NSPoint(x:644,y:624))
        mark.lineCapStyle = .round
        mark.lineJoinStyle = .round
        mark.lineWidth = 68
        NSColor(srgbRed:0.09,green:0.18,blue:0.22,alpha:1).setStroke()
        mark.stroke()
        NSGraphicsContext.current=nil
        let name="icon_\(size)x\(size)"+(scale==2 ? "@2x":"")+".png"
        try bitmap.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:path+"/"+name))
    }
}
