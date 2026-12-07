
clear;
close all;
clc;

stageTimes = struct();

%% 0. Configure ISETCam and ISETBio paths

isetcamDir = ...
    'C:\Users\luist\Documents\MATLAB\isetcam';

isetbioDir = ...
    'C:\Users\luist\Documents\MATLAB\isetbio';

addpath(genpath(isetcamDir));
addpath(genpath(isetbioDir));

%% 1. Create results folder

resultsDir = 'C:\Users\luist\Documents\MATLAB\Testing isetbio\ISETBio_Test_Results';

if ~exist(resultsDir, 'dir')
    mkdir(resultsDir);
end

%% 2. Select stimulus image

fprintf('\nSelect your stimulus image...\n');

[file, imagePath] = uigetfile( ...
    {'*.png;*.jpg;*.jpeg;*.tif', 'Image files'}, ...
    'Select your stimulus image');

if isequal(file, 0)
    error('No image selected. Simulation stopped.');
end

imageFile = fullfile(imagePath, file);

fprintf('Selected image: %s\n', imageFile);

clear file imagePath
%% 3. Create optical scene according to Broderick cropped to 48%

fprintf('\nCreating scene...\n');
scene = sceneFromFile(imageFile, 'RGB', 77.31);
scene = sceneSet(scene, 'distance', 0.4, 'fov', 25.73);

%% 4. Compute retinal image using human optics

fprintf('\nComputing retinal image...\n');

retinalImageTimer = tic;

oi = oiCreate('human');
oi = oiCompute(oi, scene, 'crop', true);

clear scene

stageTimes.RetinalImageComputationSeconds = ...
    toc(retinalImageTimer);

fprintf('\nRetinal image computed.\n');

%% 5. Select prebaked ON-center mRGC mosaic

fprintf('\nRetrieving available mRGC mosaics...\n');

[availableMosaicFileNames, prebakedMRGCMosaicDir] = ...
    mRGCMosaic.listPrebakedMosaics('type', 'ONcenterLinear');

if isempty(availableMosaicFileNames)
    error('No prebaked ON-center mRGC mosaics were found.');
end

[selectedIndex, selectionConfirmed] = listdlg( ...
    'PromptString', 'Select the mRGC mosaic to simulate:', ...
    'ListString', availableMosaicFileNames, ...
    'SelectionMode', 'single', ...
    'ListSize', [1200 400]);

if ~selectionConfirmed || isempty(selectedIndex)
    error('No mRGC mosaic selected. Simulation stopped.');
end

selectedMosaicFileName = availableMosaicFileNames{selectedIndex};

fprintf('\nSelected mRGC mosaic: %s\n', selectedMosaicFileName);

clear availableMosaicFileNames selectedIndex selectionConfirmed

%% 6. Load mRGC mosaic

mosaicTimer = tic;

fprintf('\nLoading mRGC mosaic...\n');

rgcLoadTimer = tic;

mosaicFilePath = fullfile(prebakedMRGCMosaicDir, selectedMosaicFileName);
loadedData = load(mosaicFilePath, 'theMRGCMosaic');

if ~isfield(loadedData, 'theMRGCMosaic') || ...
        isempty(loadedData.theMRGCMosaic)
    error('Could not load mRGC mosaic: %s', selectedMosaicFileName);
end

theMRGCMosaic = loadedData.theMRGCMosaic;

stageTimes.RGCMosaicLoadingSeconds = toc(rgcLoadTimer);

clear mosaicFilePath loadedData prebakedMRGCMosaicDir

%% 7. Compute cone responses

fprintf('\nComputing cone responses...\n');

coneResponseTimer = tic;

[theNoiseFreeConeMosaicExcitationsResponse, ~, ~, ~, ...
    theConeMosaicResponseTemporalSupportSeconds] = ...
    theMRGCMosaic.inputConeMosaic.compute( ...
        oi, ...
        'opticalImagePositionDegs', theMRGCMosaic.eccentricityDegs);

stageTimes.ConeResponseComputationSeconds = toc(coneResponseTimer);

clear oi

%% 9. Compute mRGC responses

fprintf('\nComputing mRGC responses...\n');

rgcResponseTimer = tic;

theNoiseFreeSpatioTemporalMRGCMosaicResponse = ...
    theMRGCMosaic.compute( ...
    theNoiseFreeConeMosaicExcitationsResponse, ...
    theConeMosaicResponseTemporalSupportSeconds);

stageTimes.RGCResponseComputationSeconds = toc(rgcResponseTimer);

clear theNoiseFreeConeMosaicExcitationsResponse theMRGCMosaic

%% 10. Save mRGC responses

outputName = regexprep(selectedMosaicFileName, ...
    '[^a-zA-Z0-9_-]', '_');

rgcResponseFile = fullfile(resultsDir, ...
    ['RGC_Response_' outputName '.mat']);

save(rgcResponseFile, ...
    'imageFile', 'selectedMosaicFileName', ...
    'theNoiseFreeSpatioTemporalMRGCMosaicResponse', ...
    'theConeMosaicResponseTemporalSupportSeconds', ...
    '-v7.3');

fprintf('mRGC responses saved.\n');

stageTimes.TotalMosaicProcessingSeconds = toc(mosaicTimer);

clear theConeMosaicResponseTemporalSupportSeconds theNoiseFreeSpatioTemporalMRGCMosaicResponse

%% 11. Save simulation metadata

save(fullfile(resultsDir, 'SimulationMetadata.mat'), ...
    'imageFile', 'selectedMosaicFileName', ...
    'stageTimes', ...
    '-v7.3');


%% 12. Final report

fprintf('\n========================================\n');
fprintf('IMAGE-TO-CONE-TO-RGC SIMULATION COMPLETED\n');
fprintf('========================================\n');

fprintf('\nSelected mosaic: %s\n', selectedMosaicFileName);

fprintf('\nProcessing times:\n');
fprintf('  Retinal image computation: %.3f s\n', ...
    stageTimes.RetinalImageComputationSeconds);
fprintf('  Mosaic loading:            %.3f s\n', ...
    stageTimes.RGCMosaicLoadingSeconds);
fprintf('  Cone response computation: %.3f s\n', ...
    stageTimes.ConeResponseComputationSeconds);
fprintf('  mRGC response computation: %.3f s\n', ...
    stageTimes.RGCResponseComputationSeconds);
fprintf('  Total mosaic processing:   %.3f s\n', ...
    stageTimes.TotalMosaicProcessingSeconds);

fprintf('\nResults saved in:\n%s\n', resultsDir);
fprintf('========================================\n');
