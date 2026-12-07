unit UnitFunctions;

interface

uses
  System.SysUtils;

function ObterPorta(const ADefault: Integer = 9000): Integer;
function SomenteNumeros(const ATexto: string): string;
function NormalizarTextoBusca(const ATexto: string): string;
function ValidarCPF(const ACpf: string): Boolean;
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

function NormalizarTextoBusca(const ATexto: string): string;
var
  I: Integer;
  LChar: Char;
  LUpper: string;
  LAnteriorEspaco: Boolean;
begin
  Result := '';
  LUpper := Trim(ATexto);
  if LUpper = '' then
    Exit;

  LAnteriorEspaco := False;
  for I := 1 to Length(LUpper) do
  begin
    LChar := LUpper[I];
    case Ord(LChar) of
      $00E1, $00E0, $00E2, $00E3, $00E4, $00C1, $00C0, $00C2, $00C3, $00C4: LChar := 'A';
      $00E9, $00E8, $00EA, $00EB, $00C9, $00C8, $00CA, $00CB: LChar := 'E';
      $00ED, $00EC, $00EE, $00EF, $00CD, $00CC, $00CE, $00CF: LChar := 'I';
      $00F3, $00F2, $00F4, $00F5, $00F6, $00D3, $00D2, $00D4, $00D5, $00D6: LChar := 'O';
      $00FA, $00F9, $00FB, $00FC, $00DA, $00D9, $00DB, $00DC: LChar := 'U';
      $00E7, $00C7: LChar := 'C';
      $00F1, $00D1: LChar := 'N';
    end;

    if CharInSet(LChar, [' ', #9, #10, #13]) then
    begin
      if not LAnteriorEspaco then
      begin
        Result := Result + ' ';
        LAnteriorEspaco := True;
      end;
    end
    else
    begin
      Result := Result + UpperCase(LChar);
      LAnteriorEspaco := False;
    end;
  end;
  Result := Trim(Result);
end;

function ValidarCPF(const ACpf: string): Boolean;
var
  LDigitos: string;
  I, LSoma, LResto, LDig1, LDig2: Integer;
  LTodosIguais: Boolean;
begin
  Result := False;
  LDigitos := SomenteNumeros(ACpf);
  if Length(LDigitos) <> 11 then
    Exit;

  LTodosIguais := True;
  for I := 2 to 11 do
  begin
    if LDigitos[I] <> LDigitos[1] then
    begin
      LTodosIguais := False;
      Break;
    end;
  end;
  if LTodosIguais then
    Exit;

  LSoma := 0;
  for I := 1 to 9 do
    LSoma := LSoma + (Ord(LDigitos[I]) - Ord('0')) * (11 - I);
  LResto := (LSoma * 10) mod 11;
  if LResto >= 10 then
    LResto := 0;
  LDig1 := LResto;

  if LDig1 <> (Ord(LDigitos[10]) - Ord('0')) then
    Exit;

  LSoma := 0;
  for I := 1 to 10 do
    LSoma := LSoma + (Ord(LDigitos[I]) - Ord('0')) * (12 - I);
  LResto := (LSoma * 10) mod 11;
  if LResto >= 10 then
    LResto := 0;
  LDig2 := LResto;

  Result := LDig2 = (Ord(LDigitos[11]) - Ord('0'));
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
