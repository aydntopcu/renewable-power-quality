function bitirme_final_kanit_topla
% Read-only bridge for the EXISTING recorded simulation files.
% Does not open models, call sim, train a model, clear the workspace or alter MATs.
% The CSV beside this function fixes the 1139 canonical paths from the user's inventory.
here = fileparts(mfilename('fullpath'));
% Do not infer delimiters: MatVariableNames contains semicolons inside one
% comma-delimited field, which can confuse automatic format detection.
listOpts = delimitedTextImportOptions('NumVariables',5);
listOpts.DataLines = [2 Inf];
listOpts.Delimiter = ',';
listOpts.VariableNames = {'dataset_family','FileName','FullPath','Bytes','MatVariableNames'};
listOpts.VariableTypes = {'string','string','string','string','string'};
listOpts.Encoding = 'UTF-8';
listOpts.ExtraColumnsRule = 'error';
P = readtable(fullfile(here,'canonical_record_paths.csv'),listOpts);
fprintf('Canonical CSV: %d rows, %d distinct names.\n', ...
    height(P),numel(unique(P.FileName)));
assert(height(P)==1139 && numel(unique(P.FileName))==1139, ...
    'Canonical list must contain 1139 distinct record names.');
desktop = fullfile(getenv('USERPROFILE'),'Desktop');
out = tempname(desktop); mkdir(out);
fid = fopen(fullfile(out,'record_metadata.jsonl'),'wt','n','UTF-8');
assert(fid~=-1,'Cannot create output file.');
closer = onCleanup(@() fclose(fid));
wanted = {'modelYolu','modelBilgisi','modelKimligi','modelHash','modelSHA256', ...
    'ayar','girdiBilgisi','olay','tohum','kimlik','kosul','deney', ...
    'grup','profilNo','ruzgarTohumu','hedefHiz_ms','dusus_pu', ...
    'cukurSuresi_ms','sablonID','yuk_kW','sure_s','kosuSuresi_s'};
R = cell(height(P),7);
for k=1:height(P)
    p = char(P.FullPath(k));
    entry = struct('file_name',char(P.FileName(k)), ...
        'family',char(P.dataset_family(k)),'source_path',p, ...
        'read_status','ok','metadata',struct(),'error','');
    modelPath = ''; sourceDay = ''; fieldsRead = '';
    try
        assert(isfile(p),'Source record is not present at its inventoried path.');
        W = whos('-file',p);
        % Only load requested SMALL metadata variables that actually exist.
        present = intersect(wanted,{W.name},'stable');
        if isempty(present), S=struct; else, S=load(p,present{:}); end
        fieldsRead = strjoin(present,';');
        for j=1:numel(present)
            name=present{j};
            try
                % Validate encodability per field, retaining a specific failure.
                jsonencode(S.(name));entry.metadata.(name)=S.(name);
            catch MEfield
                entry.metadata.(name)=struct('encoding_error',MEfield.message);
            end
        end
        if isfield(S,'modelYolu') && (ischar(S.modelYolu)||isstring(S.modelYolu))
            modelPath=char(string(S.modelYolu));
        end
        if isfield(S,'girdiBilgisi') && isstruct(S.girdiBilgisi) && isfield(S.girdiBilgisi,'gun')
            sourceDay=char(string(S.girdiBilgisi.gun));
        end
    catch ME
        entry.read_status='read_error';entry.error=ME.message;
    end
    fprintf(fid,'%s\n',jsonencode(entry));
    % A model path is a historical locator, not proof of converter topology.
    R(k,:)={char(P.dataset_family(k)),char(P.FileName(k)),modelPath,sourceDay, ...
        fieldsRead,entry.read_status,entry.error};
    if mod(k,50)==0 || k==height(P)
        fprintf('Metadata: %d / %d\n',k,height(P));
    end
end
clear closer
T=cell2table(R,'VariableNames',{'family','file_name','recorded_model_path', ...
    'source_day','metadata_fields_read','read_status','error_message'});
writetable(T,fullfile(out,'record_metadata_summary.csv'));
writetable(groupsummary(T,{'family','read_status'}),fullfile(out,'metadata_read_counts.csv'));
copyfile(fullfile(here,'canonical_record_paths.csv'),fullfile(out,'canonical_record_paths.csv'));

% Copy only a short list of saved evidence files. No directory-wide raw-data copy.
copyOpts = delimitedTextImportOptions('NumVariables',3);
copyOpts.DataLines = [2 Inf];
copyOpts.Delimiter = ',';
copyOpts.VariableNames = {'OutputName','FullPath','Bytes'};
copyOpts.VariableTypes = {'string','string','string'};
copyOpts.Encoding = 'UTF-8';
copyOpts.ExtraColumnsRule = 'error';
A=readtable(fullfile(here,'evidence_file_paths.csv'),copyOpts);
evidence=fullfile(out,'saved_evidence');mkdir(evidence);
E=cell(height(A),4);
for k=1:height(A)
    src=char(A.FullPath(k));status='missing';message='';
    if isfile(src)
        try
            copyfile(src,fullfile(evidence,char(A.OutputName(k))));status='copied';
        catch ME
            status='copy_error';message=ME.message;
        end
    end
    E(k,:)={char(A.OutputName(k)),src,status,message};
end
writetable(cell2table(E,'VariableNames',{'output_name','source_path','status','message'}), ...
    fullfile(out,'evidence_copy_status.csv'));
note=fopen(fullfile(out,'READ_ME.txt'),'wt','n','UTF-8');
fprintf(note,['Historical metadata only. Source MAT files were not edited.\n' ...
    'A recorded model path alone does not establish switching/average topology.\n' ...
    'Any missing/encoding fields remain explicit; no model type was guessed.\n' ...
    'Metadata and source paths are for advisor review; redact local paths before public release.\n']);
fclose(note);
zipPath=[out '_Final_Kanit.zip'];
zip(zipPath,{'*'},out);
fprintf('\nOK: %d / %d metadata reads.\n',sum(strcmp(T.read_status,'ok')),height(T));
fprintf('Klasor: %s\nGONDERILECEK ZIP: %s\n',out,zipPath);
end
