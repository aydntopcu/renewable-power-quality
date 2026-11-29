function [degerler, adlar] = kosuOzellikleri(x, Fs)
    kanallar = ["v_a", "v_b", "v_c", "i_a", "i_b", "i_c"];
    metrikler = ["rms_median", "rms_min", "rms_max", "rms_std", ...
                 "thd_median_pct", "thd_max_pct", ...
                 "h5_median_pct", "h7_median_pct", ...
                 "haar_d" + string(1:6) + "_energy_ratio"];
    degerler = zeros(1, numel(kanallar) * numel(metrikler));
    adlar = strings(size(degerler));

    nPeriyot = Fs / 50;
    nFFT = Fs / 5;                 % 0.2 s = 10 nominal periyot
    harmonikBin = 1 + (1:50) * 10;  % 50 Hz temel, 5 Hz FFT adimi

    for c = 1:numel(kanallar)
        y = x(:, c);

        rms50 = sqrt(mean(reshape(y, nPeriyot, []).^2, 1));

        spektrum = abs(fft(reshape(y, nFFT, []), [], 1));
        harmonikler = spektrum(harmonikBin, :);
        temel = harmonikler(1, :);
        assert(all(temel > 0), 'Bir FFT penceresinde 50 Hz temel sifir.');

        thd = 100 * sqrt(sum(harmonikler(2:50, :).^2, 1)) ./ temel;
        h5 = 100 * harmonikler(5, :) ./ temel;
        h7 = 100 * harmonikler(7, :) ./ temel;

        % Ortonormal Haar DWT. Her detay seviyesinin enerjisi,
        % ortalamasi cikarilmis sinyalin toplam enerjisine oranlanir.
        a = y - mean(y);
        toplamEnerji = sum(a.^2);
        assert(toplamEnerji > 0, 'Kanal enerjisi sifir.');
        oranlar = zeros(1, 6);

        for seviye = 1:6
            tek = a(1:2:end);
            cift = a(2:2:end);
            detay = (tek - cift) / sqrt(2);
            a = (tek + cift) / sqrt(2);
            oranlar(seviye) = sum(detay.^2) / toplamEnerji;
        end

        idx = (c-1) * numel(metrikler) + (1:numel(metrikler));
        degerler(idx) = [median(rms50), min(rms50), max(rms50), ...
                        std(rms50), median(thd), max(thd), ...
                        median(h5), median(h7), oranlar];
        adlar(idx) = kanallar(c) + "_" + metrikler;
    end
end