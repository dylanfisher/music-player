import Accelerate

/// A Hann-windowed FFT of `points` real samples, as the power of each bin from DC up to just
/// under Nyquist. Its buffers are made once, so a call allocates nothing.
final class PowerSpectrum {
    let points: Int
    /// What a full-scale sine's bin holds after `vDSP_fft_zrip`, which returns twice the DFT,
    /// through a Hann window, whose gain is a half: dividing by it makes such a sine 1.
    let fullScalePower: Float
    private let log2Points: vDSP_Length
    private let setup: FFTSetup
    private var window: [Float]
    private var windowed: [Float]
    private var real: [Float]
    private var imaginary: [Float]

    /// `points` is a power of two.
    init(points: Int) {
        precondition(points > 1 && points & (points - 1) == 0, "an FFT needs a power of two")
        self.points = points
        fullScalePower = Float(points / 2) * Float(points / 2)
        log2Points = vDSP_Length(points.trailingZeroBitCount)
        guard let setup = vDSP_create_fftsetup(log2Points, FFTRadix(kFFTRadix2)) else {
            preconditionFailure("vDSP couldn't set up an FFT of \(points) points")
        }
        self.setup = setup
        window = [Float](repeating: 0, count: points)
        windowed = [Float](repeating: 0, count: points)
        real = [Float](repeating: 0, count: points / 2)
        imaginary = [Float](repeating: 0, count: points / 2)
        vDSP_hann_window(&window, vDSP_Length(points), Int32(vDSP_HANN_DENORM))
    }

    deinit { vDSP_destroy_fftsetup(setup) }

    var bins: Int { points / 2 }

    /// Writes the Hann-windowed forward FFT of `samples`' first `points` into `real` and
    /// `imaginary` (each `bins` floats), with the packed Nyquist bin zeroed.
    func transform(
        _ samples: UnsafePointer<Float>,
        real: UnsafeMutablePointer<Float>,
        imaginary: UnsafeMutablePointer<Float>
    ) {
        vDSP_vmul(samples, 1, window, 1, &windowed, 1, vDSP_Length(points))
        var split = DSPSplitComplex(realp: real, imagp: imaginary)
        windowed.withUnsafeBytes { bytes in
            vDSP_ctoz(
                bytes.bindMemory(to: DSPComplex.self).baseAddress!, 2, &split, 1,
                vDSP_Length(bins))
        }
        vDSP_fft_zrip(setup, &split, 1, log2Points, FFTDirection(FFT_FORWARD))
        // The packed Nyquist bin, which isn't kept.
        imaginary[0] = 0
    }

    /// Writes the power of each of the `bins` bins of `samples`' first `points` into `power`.
    func power(of samples: UnsafePointer<Float>, into power: UnsafeMutablePointer<Float>) {
        real.withUnsafeMutableBufferPointer { real in
            imaginary.withUnsafeMutableBufferPointer { imaginary in
                transform(samples, real: real.baseAddress!, imaginary: imaginary.baseAddress!)
                var split = DSPSplitComplex(realp: real.baseAddress!, imagp: imaginary.baseAddress!)
                vDSP_zvmags(&split, 1, power, 1, vDSP_Length(bins))
            }
        }
    }
}

/// Where the peak of the parabola through three neighbors `a`, `b` and `c` lies, from -0.5 to
/// 0.5 of a bin from `b`'s, or 0 where they don't bend down.
func parabolicOffset(_ a: Float, _ b: Float, _ c: Float) -> Float {
    let curve = a - 2 * b + c
    return curve < 0 ? min(max(0.5 * (a - c) / curve, -0.5), 0.5) : 0
}
