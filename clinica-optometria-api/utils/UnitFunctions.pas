unit UnitFunctions;

interface

uses
  System.SysUtils;

function ObterPorta(const ADefault: Integer = 9000): Integer;
function SomenteNumeros(const ATexto: string): string;
function TryParseClinicDateTime(const AValue: string; out AResult: TDateTime): Boolean;
function FormatClinicDateISO(const AValue: TDateTime; ADateOnly: Boolean = False): string;

implementation

uses
  System.DateUtils,
  UnitConstants;

function ObterPorta(const ADefault: Integer = 9000): Integer;
var
  LPortaStr: string;
begin
  LPortaStr := GetEnvironmentVariable('PORT');
  if LPortaStr.IsEmpty then
    Result := ADefault
  else
    Result := StrToIntDef(LPortaStr, ADefault);
end;

function SomenteNumeros(const ATexto: string): string;
var
  I: Integer;
begin
  Result := '';
  for I := 1 to Length(ATexto) do
  begin
    if CharInSet(ATexto[I], ['0'..'9']) then
      Result := Result + ATexto[I];
  end;
end;

function HasExplicitTimezone(const ATrimmed: string): Boolean;
var
  LTail: string;
begin
  Result := False;
  if Length(ATrimmed) <= 10 then
    Exit;
  if ATrimmed.EndsWith('Z', True) then
    Exit(True);
  // Procura +HH:MM / -HH:MM / +HHMM / -HHMM somente apos a data (pos > 10)
  LTail := Copy(ATrimmed, 11, MaxInt);
  Result := (Pos('+', LTail) > 0) or (Pos('-', LTail) > 0);
end;

function TryParseClinicDateTime(const AValue: string; out AResult: TDateTime): Boolean;
var
  LTrim: string;
  LUtc: TDateTime;
  LY, LM, LD, LH, LMin, LSec: Integer;
  LDatePart, LTimePart: string;
  LSep: Integer;
  LDateOnly, LTimeOnly: TDateTime;
begin
  Result := False;
  AResult := 0;
  LTrim := Trim(AValue);
  if LTrim = '' then
    Exit;

  if HasExplicitTimezone(LTrim) then
  begin
    if TryISO8601ToDate(LTrim, LUtc, True) then
    begin
      AResult := IncHour(LUtc, TConstants.TimezoneOffsetHours);
      Exit(True);
    end;
    Exit(False);
  end;

  LSep := Pos('T', UpperCase(LTrim));
  if LSep = 0 then
    LSep := Pos(' ', LTrim);

  if LSep > 0 then
  begin
    LDatePart := Copy(LTrim, 1, LSep - 1);
    LTimePart := Trim(Copy(LTrim, LSep + 1, MaxInt));
  end
  else
  begin
    LDatePart := LTrim;
    LTimePart := '';
  end;

  if (Length(LDatePart) = 10) and (LDatePart[5] = '-') and (LDatePart[8] = '-') then
  begin
    LY := StrToIntDef(Copy(LDatePart, 1, 4), 0);
    LM := StrToIntDef(Copy(LDatePart, 6, 2), 0);
    LD := StrToIntDef(Copy(LDatePart, 9, 2), 0);
    if not TryEncodeDate(LY, LM, LD, LDateOnly) then
      Exit(False);

    if LTimePart = '' then
    begin
      AResult := LDateOnly;
      Exit(True);
    end;

    // Remove eventuais fracoes de segundos (.000)
    if Pos('.', LTimePart) > 0 then
      LTimePart := Copy(LTimePart, 1, Pos('.', LTimePart) - 1);

    if (Length(LTimePart) >= 5) and (LTimePart[3] = ':') then
    begin
      LH := StrToIntDef(Copy(LTimePart, 1, 2), -1);
      LMin := StrToIntDef(Copy(LTimePart, 4, 2), -1);
      if (Length(LTimePart) >= 8) and (LTimePart[6] = ':') then
        LSec := StrToIntDef(Copy(LTimePart, 7, 2), -1)
      else
        LSec := 0;

      if TryEncodeTime(LH, LMin, LSec, 0, LTimeOnly) then
      begin
        AResult := LDateOnly + LTimeOnly;
        Exit(True);
      end;
    end;
  end;
end;

function FormatClinicDateISO(const AValue: TDateTime; ADateOnly: Boolean): string;
begin
  if AValue <= 0 then
    Exit('');
  if ADateOnly then
    Result := FormatDateTime('yyyy-mm-dd', AValue)
  else
    Result := FormatDateTime('yyyy-mm-dd"T"hh:nn:ss', AValue);
end;

end.
