import UIKit
import Vision
import CoreImage
import CoreGraphics

class ImageProcessingService {
    static let shared = ImageProcessingService()
    private init() {}
    
    /// 人物を切り抜き、背景を透過させた画像を生成する
    func removeBackground(from image: UIImage, completion: @escaping (UIImage?) -> Void) {
        print("🛠 [ImageProcessingService] Starting removeBackground...")
        let normalizedImage = image.normalized()
        guard let cgImage = normalizedImage.cgImage else {
            print("❌ [ImageProcessingService] Failed to get CGImage from normalized image")
            completion(nil)
            return
        }
        
        let request = VNGeneratePersonSegmentationRequest()
        request.qualityLevel = .accurate
        
        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        
        DispatchQueue.global(qos: .userInitiated).async {
            do {
                try handler.perform([request])
                guard let maskObservation = request.results?.first as? VNPixelBufferObservation else {
                    print("❌ [ImageProcessingService] No segmentation results found")
                    completion(nil)
                    return
                }
                
                print("✅ [ImageProcessingService] Segmentation successful, applying mask...")
                let result = self.applyMaskManual(mask: maskObservation.pixelBuffer, to: normalizedImage)
                if result == nil {
                    print("❌ [ImageProcessingService] applyMaskManual returned nil")
                } else {
                    print("✅ [ImageProcessingService] Mask applied successfully")
                }
                completion(result)
            } catch {
                print("❌ [ImageProcessingService] Vision error: \(error)")
                completion(nil)
            }
        }
    }
    
    /// 背景画像に切り抜いた人物画像を重ね合わせる
    func composite(person: UIImage, background: UIImage, completion: @escaping (UIImage?) -> Void) {
        print("🛠 [ImageProcessingService] Starting composite...")
        DispatchQueue.global(qos: .userInitiated).async {
            let normBG = background.normalized()
            let normPerson = person.normalized()
            
            let bgSize = normBG.size
            let renderer = UIGraphicsImageRenderer(size: bgSize)
            
            let finalImage = renderer.image { context in
                // 背景を描画
                normBG.draw(in: CGRect(origin: .zero, size: bgSize))
                
                let maxHeight = bgSize.height
                let maxWidth = bgSize.width
                let personAspectRatio = normPerson.size.width / normPerson.size.height
                
                var targetHeight = maxHeight
                var targetWidth = targetHeight * personAspectRatio
                
                if targetWidth > maxWidth {
                    targetWidth = maxWidth
                    targetHeight = targetWidth / personAspectRatio
                }
                
                let personRect = CGRect(
                    x: (bgSize.width - targetWidth) / 2,
                    y: bgSize.height - targetHeight,
                    width: targetWidth,
                    height: targetHeight
                )
                
                // 人物を描画
                normPerson.draw(in: personRect)
            }
            
            print("✅ [ImageProcessingService] Composite completed")
            completion(finalImage)
        }
    }
    
    private func applyMaskManual(mask: CVPixelBuffer, to image: UIImage) -> UIImage? {
        guard let cgImage = image.cgImage else { 
            print("❌ [applyMaskManual] Error: Source CGImage is nil")
            return nil 
        }
        let width = cgImage.width
        let height = cgImage.height
        
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let rgbaBitmapInfo = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue)
        
        guard let context = CGContext(
            data: nil, 
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: rgbaBitmapInfo
        ) else { 
            print("❌ [applyMaskManual] Error: Failed to create RGBA context")
            return nil 
        }
        
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
        
        guard let rawData = context.data else { 
            print("❌ [applyMaskManual] Error: Context data is nil")
            return nil 
        }
        let ptr = rawData.bindMemory(to: UInt8.self, capacity: width * height * 4)
        
        let ciContext = CIContext()
        let maskCI = CIImage(cvPixelBuffer: mask)
        let scaledMaskCI = maskCI.transformed(by: CGAffineTransform(scaleX: CGFloat(width)/maskCI.extent.width, y: CGFloat(height)/maskCI.extent.height))
        
        guard let maskCG = ciContext.createCGImage(scaledMaskCI, from: scaledMaskCI.extent) else { 
            print("❌ [applyMaskManual] Error: Failed to create mask CGImage")
            return nil 
        }
        
        let maskPixels = extractLuminanceFromCGImage(maskCG, width: width, height: height)
        if maskPixels.isEmpty {
            print("❌ [applyMaskManual] Error: Mask pixels are empty")
            return nil
        }
        
        for i in 0..<(width * height) {
            if i < maskPixels.count {
                let alphaValue = maskPixels[i]
                let finalAlpha = (alphaValue < 50) ? 0 : alphaValue
                let multiplier = Float(finalAlpha) / 255.0
                
                ptr[i * 4] = UInt8(Float(ptr[i * 4]) * multiplier)     // R
                ptr[i * 4 + 1] = UInt8(Float(ptr[i * 4 + 1]) * multiplier) // G
                ptr[i * 4 + 2] = UInt8(Float(ptr[i * 4 + 2]) * multiplier) // B
                ptr[i * 4 + 3] = finalAlpha                                 // A
            }
        }
        
        let finalData = Data(bytes: ptr, count: width * height * 4)
        guard let provider = CGDataProvider(data: finalData as CFData) else { return nil }
        
        guard let resultCGImage = CGImage(
            width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
            space: colorSpace, bitmapInfo: rgbaBitmapInfo,
            provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent) else { return nil }
        
        return UIImage(cgImage: resultCGImage)
    }

    private func extractLuminanceFromCGImage(_ cgImage: CGImage, width: Int, height: Int) -> [UInt8] {
        let colorSpace = CGColorSpaceCreateDeviceGray()
        let grayBitmapInfo = CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue)
        
        guard let context = CGContext(
            data: nil, 
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width,
            space: colorSpace,
            bitmapInfo: grayBitmapInfo
        ) else { return [] }
        
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
        
        guard let rawData = context.data else { return [] }
        let ptr = rawData.bindMemory(to: UInt8.self, capacity: width * height)
        return Array(UnsafeBufferPointer(start: ptr, count: width * height))
    }
}

extension UIImage {
    /// 画像の向きを .up に統一し、ピクセルデータを物理的に再配置した画像を返す
    func normalized() -> UIImage {
        if imageOrientation == .up { return self }
        
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = self.scale
        let renderer = UIGraphicsImageRenderer(size: self.size, format: format)
        
        let normalizedImage = renderer.image { _ in
            self.draw(in: CGRect(origin: .zero, size: self.size))
        }
        
        return normalizedImage
    }
}
