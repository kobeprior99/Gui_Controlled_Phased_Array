%% OAM Antenna Array: Mode Purity With and Without Phase / Amplitude Error
% Nx x Ny isotropic element array in the xy-plane. Element excitation phase
% is l_mode * (azimuthal angle of the element about the array center).
% The field is sampled on a ring in the transverse plane at the far-field
% distance z_ff = 2*D^2/lambda and decomposed into OAM modes l = -6..6.
%
% The ring radius is chosen from the computed field, separately for each
% OAM mode: the ideal (error-free) field is evaluated on a polar grid, its
% azimuthally averaged |E| profile is found, and the radius is taken at
% either the crest of the donut ('peak') or the first rise out of the
% on-axis null ('threshold'). The same ring is then used for all four
% error cases of that mode so the comparison is like for like.
%
% Cases compared for each OAM mode:
%   1) Ideal (no error)
%   2) Phase-shifter error only
%   3) Amplitude (port gain) error only
%   4) Phase + amplitude error
%
% Because the errors are random, each error case is averaged over a Monte
% Carlo set of draws (N_trials) so the purity numbers are not just one
% lucky/unlucky realization. Error bars show +/- 1 std across draws.

clear; clc; close all;

%% ---------------- Global Plot Style Defaults ----------------
set(groot, 'defaultAxesFontSize', 14);
set(groot, 'defaultAxesLabelFontSizeMultiplier', 1.15);
set(groot, 'defaultAxesTitleFontSizeMultiplier', 1.25);
set(groot, 'defaultAxesFontName', 'Helvetica');
set(groot, 'defaultLegendFontSize', 12);
set(groot, 'defaultLegendFontName', 'Helvetica');
set(groot, 'defaultLineMarkerSize', 8);
set(groot, 'defaultLineLineWidth', 1.5);
set(groot, 'defaultTextFontSize', 14);
set(groot, 'defaultColorbarFontSize', 12);

%% ---------------- User Parameters ----------------
dx_m   = 48.3e-3;   % element spacing in x [m]
dy_m   = 56.4e-3;   % element spacing in y [m]
Nx     = 4;         % elements in x
Ny     = 4;         % elements in y
f0     = 2.1e9;     % operating frequency [Hz]

modes = [1 2];      % OAM modes to compare

% ---- Integration ring selection (applied per mode, from the ideal field) ----
ring_method         = 'threshold';   % 'peak'      -> crest of the donut (first local max after the null)
                                % 'threshold' -> first radius where |E| rises out of the null
ring_thresh_dB      = -3;       % threshold level for 'threshold' method [dB re. profile peak]
ring_min_prominence = 0.05;     % min prominence for peak detection (normalized profile)

% ---- Error model (3-sigma convention: sigma = spec/3, hard-clipped at +/- spec) ----
phase_error_rms     = 10.5;   % digital phase shifter error bound [deg]
amplitude_error_rms = 10;     % port amplitude error bound [dB]

N_trials = 500;     % Monte Carlo draws for the error cases
rng(0);             % repeatability

l_range = -6:6;     % OAM modes included in the purity decomposition

%% ---------------- Constants ----------------
c0      = 299792458;
lambda0 = c0/f0;
k0      = 2*pi/lambda0;

%% ---------------- Array Geometry (centered on origin) ----------------
ix = (0:Nx-1) - (Nx-1)/2;
iy = (0:Ny-1) - (Ny-1)/2;
[Xe, Ye] = meshgrid(ix*dx_m, iy*dy_m);
Xe = Xe(:); Ye = Ye(:);
Nelem = numel(Xe);

phi_elem = atan2(Ye, Xe);          % azimuth of each element

%% ---------------- Far-field Distance and Observation Extent ----------------
Dmat = sqrt((Xe - Xe').^2 + (Ye - Ye').^2);
D    = max(Dmat(:));
z_ff = 2*D^2/lambda0;

theta_max_deg = 40;
span = z_ff*tan(deg2rad(theta_max_deg));

fprintf('Array: %dx%d, dx = %.1f mm, dy = %.1f mm, f0 = %.2f GHz\n', ...
    Nx, Ny, dx_m*1e3, dy_m*1e3, f0/1e9);
fprintf('Wavelength = %.4f m, D = %.4f m, z_ff = %.4f m\n\n', lambda0, D, z_ff);

%% ---------------- Case Definitions ----------------
case_names = {'Ideal (no error)', 'Phase error only', ...
              'Amplitude error only', 'Phase + amplitude error'};
case_phase = [false true  false true ];
case_amp   = [false false true  true ];
Ncase  = numel(case_names);
Nmodes = numel(modes);

%% ---------------- Ring Radius per Mode (from ideal field profile) ----------------
% Polar grid for the azimuthally averaged radial |E| profile
Nr     = 500;
Nphi_t = 180;
r_vec  = linspace(0, span, Nr);
phi_t  = linspace(0, 2*pi, Nphi_t);
[Rg, PHg] = meshgrid(r_vec, phi_t);                    % [Nphi_t x Nr]
xp = Rg(:).*cos(PHg(:));
yp = Rg(:).*sin(PHg(:));
Rn_p = sqrt((xp - Xe.').^2 + (yp - Ye.').^2 + z_ff^2); % [Nphi_t*Nr x Nelem]
Gp   = exp(-1j*k0*Rn_p) ./ Rn_p;

r_ring = zeros(1, Nmodes);
prof_n_all = zeros(Nmodes, Nr);

for m = 1:Nmodes
    exc_ideal = exp(1j*modes(m)*phi_elem);
    Ep   = reshape(Gp * exc_ideal, size(Rg));
    prof = mean(abs(Ep), 1);                           % mean over azimuth
    prof_n = prof / max(prof);
    prof_n_all(m, :) = prof_n;

    switch ring_method
        case 'peak'
            idx = find(islocalmax(prof_n, 'MinProminence', ring_min_prominence), 1, 'first');
            if isempty(idx), [~, idx] = max(prof_n); end
        case 'threshold'
            thresh_lin = 10^(ring_thresh_dB/20);
            idx = find(prof_n >= thresh_lin, 1, 'first');
            if isempty(idx), [~, idx] = max(prof_n); end
        otherwise
            error('ring_method must be ''peak'' or ''threshold''.');
    end
    r_ring(m) = r_vec(idx);

    fprintf('l = %d: ring radius (%s) = %.4f m  (%.1f deg off-axis)\n', ...
        modes(m), ring_method, r_ring(m), rad2deg(atan(r_ring(m)/z_ff)));
    if r_ring(m) > 0.9*span
        warning('l = %d ring radius is near the plane edge; consider increasing theta_max_deg.', modes(m));
    end
end
fprintf('\n');

% Radial profile check
figure('Name', 'Radial Magnitude Profiles');
hold on;
for m = 1:Nmodes
    h = plot(r_vec, 20*log10(prof_n_all(m, :)), 'DisplayName', sprintf('l = %d', modes(m)));
    xline(r_ring(m), '--', sprintf('r = %.2f m', r_ring(m)), 'Color', h.Color, ...
        'HandleVisibility', 'off', 'LabelVerticalAlignment', 'bottom');
end
hold off; grid on; ylim([-40 3]);
xlabel('r [m]'); ylabel('|E| [dB, normalized]');
title('Azimuth-averaged radial profile (ideal excitation)');
legend('Location', 'southeast');

%% ---------------- Ring Sampling Matrices (one per mode) ----------------
phi_ring = linspace(0, 2*pi, 361).';

% Propagation matrix from each element to each ring point (spherical waves).
% Ring field for any excitation vector is then simply G*excitation.
G_all = cell(1, Nmodes);
for m = 1:Nmodes
    xr = r_ring(m)*cos(phi_ring);
    yr = r_ring(m)*sin(phi_ring);
    Rn = sqrt((xr - Xe.').^2 + (yr - Ye.').^2 + z_ff^2);   % [361 x Nelem]
    G_all{m} = exp(-1j*k0*Rn) ./ Rn;
end

% OAM basis for the decomposition: [361 x numel(l_range)]
B = exp(-1j * phi_ring * l_range);

%% ---------------- Random Error Draws (shared across modes and cases) ----------------
% Same draws are reused for every mode/case so differences come from the
% error type, not from different random numbers.
ph_sigma  = phase_error_rms/3;
amp_sigma = amplitude_error_rms/3;

phase_err_deg = ph_sigma  * randn(N_trials, Nelem);
phase_err_deg = max(min(phase_err_deg,  phase_error_rms),     -phase_error_rms);
amp_err_dB    = amp_sigma * randn(N_trials, Nelem);
amp_err_dB    = max(min(amp_err_dB,     amplitude_error_rms), -amplitude_error_rms);

%% ---------------- Mode Purity Computation ----------------
% spectrum(mode, case, trial, l)
spectrum = zeros(Nmodes, Ncase, N_trials, numel(l_range));

for m = 1:Nmodes
    l_mode = modes(m);
    base_phase = l_mode * phi_elem;                  % [Nelem x 1]
    G = G_all{m};                                    % ring matrix for this mode

    for c = 1:Ncase
        if ~(case_phase(c) || case_amp(c))
            ntr = 1;                                 % ideal case is deterministic
        else
            ntr = N_trials;
        end

        for t = 1:ntr
            ph  = base_phase;
            amp = ones(Nelem, 1);
            if case_phase(c)
                ph = ph + deg2rad(phase_err_deg(t, :).');
            end
            if case_amp(c)
                amp = amp .* 10.^(amp_err_dB(t, :).'/20);
            end
            excitation = amp .* exp(1j*ph);

            Ering = G * excitation;                              % [361 x 1]
            c_l   = (1/(2*pi)) * trapz(phi_ring, Ering .* B, 1); % [1 x nL]
            p     = abs(c_l).^2;
            spectrum(m, c, t, :) = p / sum(p);
        end

        if ntr == 1                                  % replicate ideal result for stats
            spectrum(m, c, 2:end, :) = repmat(spectrum(m, c, 1, :), 1, 1, N_trials-1, 1);
        end
    end
end

%% ---------------- Summary Statistics ----------------
spec_mean = squeeze(mean(spectrum, 3));              % [Nmodes x Ncase x nL]

purity_all = zeros(Nmodes, Ncase, N_trials);         % purity of the designed mode
for m = 1:Nmodes
    idx = find(l_range == modes(m));
    purity_all(m, :, :) = spectrum(m, :, :, idx);
end
purity_mean = mean(purity_all, 3);                   % [Nmodes x Ncase]
purity_std  = std(purity_all, 0, 3);

fprintf('Designed-mode purity (mean +/- std over %d draws):\n', N_trials);
fprintf('%-28s', 'Case');
for m = 1:Nmodes, fprintf('   l = %d          ', modes(m)); end
fprintf('\n');
for c = 1:Ncase
    fprintf('%-28s', case_names{c});
    for m = 1:Nmodes
        fprintf('   %6.2f%% +/- %4.2f', 100*purity_mean(m,c), 100*purity_std(m,c));
    end
    fprintf('\n');
end
fprintf('\n');

colors = [0.20 0.20 0.20;     % ideal
          0.00 0.45 0.74;     % phase
          0.85 0.33 0.10;     % amplitude
          0.47 0.67 0.19];    % both

%% ---------------- Figure 1: Purity Spectra (one panel per mode) ----------------
figure('Name', 'OAM Mode Spectra', 'Position', [100 100 1300 500]);
tiledlayout(1, Nmodes, 'TileSpacing', 'compact');
for m = 1:Nmodes
    nexttile;
    Y = squeeze(spec_mean(m, :, :)).';               % [nL x Ncase]
    b = bar(l_range, Y, 'grouped');
    for c = 1:Ncase, b(c).FaceColor = colors(c, :); end
    grid on;
    xlabel('OAM mode index l'); ylabel('Normalized modal power');
    title(sprintf('Designed l = %d (ring r = %.2f m)', modes(m), r_ring(m)));
    xticks(l_range); xlim([l_range(1)-0.7, l_range(end)+0.7]); ylim([0 1]);
    if m == 1, legend(case_names, 'Location', 'northeast'); end
end
sgtitle('Mode Purity Spectrum (mean over error draws)');

%% ---------------- Figure 2: Designed-Mode Purity Summary ----------------
figure('Name', 'OAM Purity Summary', 'Position', [150 150 900 600]);
b = bar(1:Nmodes, purity_mean*100, 'grouped');
hold on;
for c = 1:Ncase
    b(c).FaceColor = colors(c, :);
    xpos = b(c).XEndPoints;
    errorbar(xpos, purity_mean(:, c)*100, purity_std(:, c)*100, 'k', ...
        'LineStyle', 'none', 'CapSize', 8);
    for m = 1:Nmodes
        text(xpos(m), purity_mean(m, c)*100 + purity_std(m, c)*100 + 1.5, ...
            sprintf('%.1f%%', 100*purity_mean(m, c)), ...
            'HorizontalAlignment', 'center', 'FontSize', 11);
    end
end
hold off; grid on;
set(gca, 'XTick', 1:Nmodes, ...
    'XTickLabel', arrayfun(@(l) sprintf('$\\ell = %d$', l), modes, 'UniformOutput', false), ...
    'TickLabelInterpreter', 'latex');
ylabel('Designed-mode purity [%]');
ylim([0 110]);
legend(b, case_names, 'Location', 'southwest');
title(sprintf('OAM Mode Purity vs. Error (%.1f%s phase, %.0f dB amp, %d draws)', ...
    phase_error_rms, char(176), amplitude_error_rms, N_trials));