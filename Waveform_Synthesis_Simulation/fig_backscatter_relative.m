%% fig_backscatter_relative.m
% Backscattered power of structured beam modes (LG_0^1, LG_0^2, HG_10)
% relative to the LG_0^0 (fundamental Gaussian) baseline, at the same
% object orientation angle Theta.
%
%   Delta_dB(mode, Theta) = P_mode(Theta) - P_LG00(Theta)   [dB]
%
% Positive bars => structured mode exceeds the baseline at that
% orientation. Bars that clear the +3 dB significance threshold are
% outlined in black with an asterisk marker above them (MATLAB has no
% built-in bar hatching without extra toolboxes, so this stands in for
% the hatched bars in the Python/matplotlib version).
%
% Edit THETA_DEG / RAW_DBFS below to update with new measurements —
% everything else recomputes and redraws automatically.

clear; clc; close all;

%% ------------------------------------------------------------------
%  1. DATA
%  ------------------------------------------------------------------
THETA_DEG = [-45 -30 -15 0 15 30 45];

% Rows = waveform, columns = Theta, in the same order as THETA_DEG.
% Row order: LG_0^0 (baseline), LG_0^1, LG_0^2, HG_10
RAW_DBFS = [ ...
    11.54  18.02  28.93  24.02  16.57  12.60   3.48 ;   % LG_0^0 (baseline)
     5.63  15.17  23.89  27.03  14.13  15.58   6.96 ;   % LG_0^1
     9.06  18.87  25.75  21.33   9.20   7.13   3.88 ;   % LG_0^2
     2.31  13.71  26.68  32.18  12.97  11.43   2.10 ];  % HG_10

waveformLabels = {'$LG_0^1$', '$LG_0^2$', '$HG_{10}$'};
sigThresholdDB = 3.0;   % ">3 dB improvement" significance threshold

%% ------------------------------------------------------------------
%  2. DERIVE RELATIVE POWER (dB) vs. baseline, same Theta
%  ------------------------------------------------------------------
baseline   = RAW_DBFS(1, :);
structured = RAW_DBFS(2:end, :);              % 3 x nTheta
deltaDB    = structured - baseline;           % broadcast subtraction

nModes  = size(deltaDB, 1);
nTheta  = numel(THETA_DEG);

%% ------------------------------------------------------------------
%  3. FIGURE STYLE (IEEE/conference-column friendly)
%  ------------------------------------------------------------------
figWidthIn  = 3.09*1.52;   % single IEEE column width
figHeightIn = 1.92*1.52;

colors = [ ...
    0.129 0.400 0.675 ;   % LG_0^1 - blue
    0.404 0.663 0.812 ;   % LG_0^2 - light blue
    0.698 0.094 0.169 ];  % HG_10  - red

fig = figure('Units', 'inches', 'Position', [1 1 figWidthIn figHeightIn], ...
             'Color', 'w');
ax = axes('Parent', fig);
hold(ax, 'on');

set(ax, 'FontName', 'Times New Roman', 'FontSize', 9, 'LineWidth', 0.8);

%% ------------------------------------------------------------------
%  4. GROUPED BARS
%  ------------------------------------------------------------------
x = 1:nTheta;
b = bar(ax, x, deltaDB', 'grouped');

for i = 1:nModes
    b(i).FaceColor = colors(i, :);
    b(i).EdgeColor = 'k';
    b(i).LineWidth = 0.4;
    b(i).DisplayName = waveformLabels{i};
end

% Zero reference (baseline itself)
yline(ax, 0, 'Color', 'k', 'LineWidth', 0.8, 'HandleVisibility', 'off');

% +3 dB significance threshold
yline(ax, sigThresholdDB, '--', 'Color', [0.35 0.35 0.35], ...
      'LineWidth', 0.9, 'HandleVisibility', 'off');
text(ax, nTheta - 0.45, sigThresholdDB + 0.4, ...
     sprintf('+%.0f dB threshold', sigThresholdDB), ...
     'Color', [0.35 0.35 0.35], 'FontSize', 7, ...
     'HorizontalAlignment', 'right', 'VerticalAlignment', 'bottom');

% Emphasize bars that clear the significance threshold: thicker black
% edge + asterisk marker above the bar (stand-in for hatching)
for i = 1:nModes
    xdata = b(i).XEndPoints;
    for j = 1:nTheta
        if deltaDB(i, j) > sigThresholdDB
            b(i).EdgeColor  = 'k';           % keep default; per-bar edge
                                              % emphasis done via marker
            plot(ax, xdata(j), deltaDB(i, j) + 0.6, 'k*', ...
                 'MarkerSize', 6, 'HandleVisibility', 'off');
        end
    end
end

%% ------------------------------------------------------------------
%  5. AXES / LABELS / TITLE
%  ------------------------------------------------------------------
xticks(ax, x);
xticklabels(ax, arrayfun(@(t) sprintf('%+d^{\\circ}', t), THETA_DEG, ...
                          'UniformOutput', false));
% Fix the 0 degree label (no leading '+')
xt = get(ax, 'XTickLabel');
xt{THETA_DEG == 0} = '0^{\circ}';
set(ax, 'XTickLabel', xt);

xlabel(ax, 'Object Rotation Angle, $\Theta$', 'Interpreter', 'latex');
ylabel(ax, '$P_{\mathrm{mode}} - P_{LG_0^0}$ (dB)', 'Interpreter', 'latex');

ylim(ax, [-10 10]);
yticks(ax, -10:2:10);
grid(ax, 'on');
ax.YGrid = 'on';
ax.XGrid = 'off';
ax.GridAlpha = 0.3;
ax.Layer = 'top';
box(ax, 'off');

lgd = legend(ax, waveformLabels, 'Interpreter', 'latex', ...
             'Location', 'northwest', 'Box', 'off', 'FontSize', 8);

hold(ax, 'off');

%% ------------------------------------------------------------------
%  6. EXPORT — vector (PDF/EPS) for the paper, PNG for quick preview
%  ------------------------------------------------------------------
set(fig, 'PaperPositionMode', 'auto');
exportgraphics(fig, 'backscatter_relative_to_LG00_matlab.pdf', ...
                'ContentType', 'vector');
exportgraphics(fig, 'backscatter_relative_to_LG00_matlab.eps', ...
                'ContentType', 'vector');
exportgraphics(fig, 'backscatter_relative_to_LG00_matlab.png', ...
                'Resolution', 300);
exportgraphics(fig, 'backscatter_relative_to_LG00_matlab.svg', ...
               'ContentType', 'vector');
fprintf('Saved: backscatter_relative_to_LG00_matlab.{pdf,eps,png}\n');