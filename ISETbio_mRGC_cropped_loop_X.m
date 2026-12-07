
clear;
close all;
clc;

%% 0. Configure ISETCam and ISETBio paths

isetcamDir = ...
    'C:\Users\luist\Documents\MATLAB\isetcam';

isetbioDir = ...
    'C:\Users\luist\Documents\MATLAB\isetbio';

addpath(genpath(isetcamDir));
addpath(genpath(isetbioDir));


%% 1. Configure results directory

resultsDir = ...
    'C:\Users\luist\Documents\MATLAB\Testing isetbio\ISETBio_Test_Results_loop';

if ~exist(resultsDir, 'dir')
    mkdir(resultsDir);
end


%% 2. Select parent stimulus directory

fprintf('\nSelect the parent folder containing your stimulus folders...\n');

stimulusRootDir = uigetdir( ...
    pwd, ...
    'Select parent stimulus folder');

if isequal(stimulusRootDir, 0)
    error('No stimulus folder selected. Simulation stopped.');
end


%% 3. Select stimulus subfolders

folderContents = dir(stimulusRootDir);

isSubfolder = [folderContents.isdir];

subfolderContents = folderContents(isSubfolder);

subfolderNames = {subfolderContents.name};

% Remove "." and ".."
subfolderNames = subfolderNames( ...
    ~ismember(subfolderNames, {'.', '..'}));

if isempty(subfolderNames)
    error('No subfolders were found in the selected directory.');
end

[selectedFolderIndices, selectionConfirmed] = listdlg( ...
    'PromptString', 'Select the stimulus folders to process:', ...
    'ListString', subfolderNames, ...
    'SelectionMode', 'multiple', ...
    'ListSize', [500 400]);

if ~selectionConfirmed || isempty(selectedFolderIndices)
    error('No stimulus folders selected. Simulation stopped.');
end

selectedFolderNames = subfolderNames(selectedFolderIndices);

fprintf('\nSelected stimulus folders:\n');

for k = 1:numel(selectedFolderNames)
    fprintf('  %s\n', selectedFolderNames{k});
end

clear folderContents isSubfolder subfolderContents
clear subfolderNames selectedFolderIndices selectionConfirmed


%% 4. Select prebaked ON-center mRGC mosaic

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


%% 5. Load mRGC mosaic

fprintf('\nLoading mRGC mosaic...\n');

rgcLoadTimer = tic;

mosaicFilePath = fullfile( ...
    prebakedMRGCMosaicDir, selectedMosaicFileName);

loadedData = load(mosaicFilePath, 'theMRGCMosaic');

if ~isfield(loadedData, 'theMRGCMosaic') || ...
        isempty(loadedData.theMRGCMosaic)

    error('Could not load mRGC mosaic: %s', selectedMosaicFileName);

end

theMRGCMosaic = loadedData.theMRGCMosaic;

mosaicLoadingTimeSeconds = toc(rgcLoadTimer);

fprintf('mRGC mosaic loaded successfully.\n');
fprintf('Mosaic loading time: %.3f seconds\n', ...
    mosaicLoadingTimeSeconds);

clear mosaicFilePath loadedData prebakedMRGCMosaicDir


%% 6. Create mosaic-specific output directory

outputMosaicName = regexprep( ...
    selectedMosaicFileName, ...
    '[^a-zA-Z0-9_-]', '_');

% Keep the folder name short.
maxMosaicNameLength = 44;

if numel(outputMosaicName) > maxMosaicNameLength
    outputMosaicName = outputMosaicName(1:maxMosaicNameLength);
end

mosaicResultsDir = fullfile(resultsDir, outputMosaicName);

if ~exist(mosaicResultsDir, 'dir')
    mkdir(mosaicResultsDir);
end


%% 7. Initialize processing summary

processedStimuli = struct( ...
    'imageFile', {}, ...
    'responseFile', {}, ...
    'outputDirectory', {}, ...
    'stageTimes', {});

imageExtensions = {'.png', '.jpg', '.jpeg', '.tif'};

totalStimuliProcessed = 0;


%% 8. Process every image in every selected folder

for folderIndex = 1:numel(selectedFolderNames)

    currentFolderName = selectedFolderNames{folderIndex};

    currentStimulusDir = fullfile( ...
        stimulusRootDir, currentFolderName);

    fprintf('\n========================================\n');
    fprintf('PROCESSING FOLDER: %s\n', currentFolderName);
    fprintf('========================================\n');


    % Find image files directly inside this folder

    folderFiles = dir(currentStimulusDir);

    isImage = false(size(folderFiles));

    for fileIndex = 1:numel(folderFiles)

        if folderFiles(fileIndex).isdir
            continue;
        end

        [~, ~, fileExtension] = fileparts( ...
            folderFiles(fileIndex).name);

        isImage(fileIndex) = any(strcmpi( ...
            fileExtension, imageExtensions));

    end

    imageFiles = folderFiles(isImage);

    if isempty(imageFiles)

        fprintf('No supported image files found. Skipping folder.\n');
        continue;

    end


    % Process each image in the current folder

    for imageIndex = 1:numel(imageFiles)

        imageFileName = imageFiles(imageIndex).name;

        imageFile = fullfile( ...
            currentStimulusDir, imageFileName);

        fprintf('\n----------------------------------------\n');
        fprintf('Stimulus %d: %s\n', ...
            imageIndex, imageFileName);
        fprintf('----------------------------------------\n');


        %% Initialize timing information for this stimulus

        stageTimes = struct();

        stageTimes.RGCMosaicLoadingSeconds = ...
            mosaicLoadingTimeSeconds;

        stimulusProcessingTimer = tic;


        %% 8.1 Create optical scene

        fprintf('\nCreating scene...\n');

        retinalImageTimer = tic;

        scene = sceneFromFile(imageFile, 'RGB', 77.31);

        scene = sceneSet(scene, ...
            'distance', 0.4, ...
            'fov', 25.73);


        %% 8.2 Compute retinal image using human optics

        fprintf('\nComputing retinal image...\n');

        oi = oiCreate('human');

        oi = oiCompute(oi, scene, 'crop', true);

        clear scene

        stageTimes.RetinalImageComputationSeconds = ...
            toc(retinalImageTimer);

        fprintf('Retinal image computed.\n');


        %% 8.3 Compute cone responses

        fprintf('\nComputing cone responses...\n');

        coneResponseTimer = tic;

        [theNoiseFreeConeMosaicExcitationsResponse, ~, ~, ~, ...
            theConeMosaicResponseTemporalSupportSeconds] = ...
            theMRGCMosaic.inputConeMosaic.compute( ...
                oi, ...
                'opticalImagePositionDegs', ...
                theMRGCMosaic.eccentricityDegs);

        stageTimes.ConeResponseComputationSeconds = ...
            toc(coneResponseTimer);

        clear oi

        fprintf('Cone responses computed.\n');


        %% 8.4 Compute mRGC responses

        fprintf('\nComputing mRGC responses...\n');

        rgcResponseTimer = tic;

        theNoiseFreeSpatioTemporalMRGCMosaicResponse = ...
            theMRGCMosaic.compute( ...
                theNoiseFreeConeMosaicExcitationsResponse, ...
                theConeMosaicResponseTemporalSupportSeconds);

        stageTimes.RGCResponseComputationSeconds = ...
            toc(rgcResponseTimer);

        clear theNoiseFreeConeMosaicExcitationsResponse

        fprintf('mRGC responses computed.\n');


        %% 8.5 Create individual output directory

        [~, stimulusBaseName, ~] = fileparts(imageFileName);

        outputStimulusName = regexprep( ...
            stimulusBaseName, ...
            '[^a-zA-Z0-9_-]', '_');

        % Keep stimulus folder names reasonably short.
        maxStimulusNameLength = 60;

        if numel(outputStimulusName) > maxStimulusNameLength
            outputStimulusName = outputStimulusName(1:maxStimulusNameLength);
        end

        stimulusResultsDir = fullfile( ...
            mosaicResultsDir, ...
            currentFolderName, ...
            outputStimulusName);

        if ~exist(stimulusResultsDir, 'dir')
            mkdir(stimulusResultsDir);
        end

        %% 8.6 Save mRGC responses

        rgcResponseFile = fullfile( ...
            stimulusResultsDir, ...
            'RGC_Response.mat');

        % Print the full path and its character length.
        fprintf('\nSaving response to:\n%s\n', rgcResponseFile);

        save(rgcResponseFile, ...
            'imageFile', ...
            'selectedMosaicFileName', ...
            'theNoiseFreeSpatioTemporalMRGCMosaicResponse', ...
            'theConeMosaicResponseTemporalSupportSeconds', ...
            '-v7.3');

        fprintf('\nmRGC responses saved successfully.\n');

        %% 8.7 Complete timing information

        stageTimes.TotalMosaicProcessingSeconds = ...
            toc(stimulusProcessingTimer);


        %% 8.8 Save individual stimulus metadata

        metadataFile = fullfile( ...
            stimulusResultsDir, ...
            'SimulationMetadata.mat');

        save(metadataFile, ...
            'imageFile', ...
            'selectedMosaicFileName', ...
            'stageTimes', ...
            '-v7.3');


        %% 8.9 Record stimulus in overall processing summary

        totalStimuliProcessed = totalStimuliProcessed + 1;

        processedStimuli(totalStimuliProcessed).imageFile = imageFile;

        processedStimuli(totalStimuliProcessed).responseFile = ...
            rgcResponseFile;

        processedStimuli(totalStimuliProcessed).outputDirectory = ...
            stimulusResultsDir;

        processedStimuli(totalStimuliProcessed).stageTimes = ...
            stageTimes;


        %% 8.10 Clear stimulus-specific variables

        clear scene oi
        clear theNoiseFreeConeMosaicExcitationsResponse
        clear theNoiseFreeSpatioTemporalMRGCMosaicResponse
        clear theConeMosaicResponseTemporalSupportSeconds

        clear imageFile imageFileName
        clear stimulusBaseName stimulusExtension
        clear outputStimulusName
        clear stimulusResultsDir rgcResponseFile metadataFile
        clear retinalImageTimer coneResponseTimer rgcResponseTimer
        clear stimulusProcessingTimer stageTimes

        fprintf('\nStimulus processing completed.\n');

    end

    clear folderFiles imageFiles isImage

end


%% 9. Release mRGC mosaic

clear theMRGCMosaic


%% 10. Save overall simulation summary

runMetadata = struct();

runMetadata.stimulusRootDir = stimulusRootDir;
runMetadata.selectedFolderNames = selectedFolderNames;
runMetadata.selectedMosaicFileName = selectedMosaicFileName;
runMetadata.mosaicLoadingTimeSeconds = mosaicLoadingTimeSeconds;
runMetadata.totalStimuliProcessed = totalStimuliProcessed;
runMetadata.processedStimuli = processedStimuli;

save(fullfile(mosaicResultsDir, 'RunSummary.mat'), ...
    'runMetadata', ...
    '-v7.3');


%% 11. Final report

fprintf('\n========================================\n');
fprintf('BATCH IMAGE-TO-CONE-TO-RGC SIMULATION COMPLETED\n');
fprintf('========================================\n');

fprintf('\nSelected mosaic: %s\n', selectedMosaicFileName);

fprintf('Mosaic loading time: %.3f seconds\n', ...
    mosaicLoadingTimeSeconds);

fprintf('\nTotal stimuli processed: %d\n', ...
    totalStimuliProcessed);

fprintf('\nResults saved in:\n%s\n', mosaicResultsDir);

fprintf('========================================\n');
