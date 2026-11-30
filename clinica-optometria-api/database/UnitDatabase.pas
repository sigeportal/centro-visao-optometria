unit UnitDatabase;

interface

uses
  UnitConnection.Model.Interfaces;

type
  TDatabase = class
  public
    class function Connection: iConnection;
    class function Query: iQuery;
  end;

implementation

uses
  System.SysUtils,
  System.Classes,
  System.SyncObjs,
  System.Generics.Collections,
  Data.DB,
  FireDAC.Stan.Intf,
  FireDAC.Stan.Option,
  FireDAC.Stan.Error,
  FireDAC.UI.Intf,
  FireDAC.Phys.Intf,
  FireDAC.Stan.Def,
  FireDAC.Stan.Pool,
  FireDAC.Stan.Async,
  FireDAC.Phys,
  FireDAC.Phys.FB,
  FireDAC.Phys.FBDef,
  FireDAC.Stan.Param,
  FireDAC.DatS,
  FireDAC.DApt.Intf,
  FireDAC.DApt,
  FireDAC.Comp.DataSet,
  FireDAC.Comp.Client,
  FireDAC.ConsoleUI.Wait,
  UnitConstants;

const
  CONNECTION_DEF_NAME = 'ClinicaOptometriaFB';

var
  GDbLock: TCriticalSection;
  GDefInitialized: Boolean;
  GConnection: iConnection;
  GFBDriverLink: TFDPhysFBDriverLink;

procedure EnsureConnectionDef;
var
  LParams: TStringList;
begin
  if GDefInitialized then
    Exit;

  GDbLock.Enter;
  try
    if GDefInitialized then
      Exit;

    if (TConstants.FBVendorLib <> '') and (not Assigned(GFBDriverLink)) then
    begin
      GFBDriverLink := TFDPhysFBDriverLink.Create(nil);
      GFBDriverLink.VendorLib := TConstants.FBVendorLib;
    end;

    if FDManager.ConnectionDefs.FindConnectionDef(CONNECTION_DEF_NAME) = nil then
    begin
      LParams := TStringList.Create;
      try
        LParams.Add('DriverID=FB');
        LParams.Add('Database=' + TConstants.DBName);
        LParams.Add('User_Name=' + TConstants.DBUser);
        LParams.Add('Password=' + TConstants.DBPass);
        LParams.Add('CharacterSet=UTF8');
        LParams.Add('Pooled=True');
        LParams.Add('POOL_MaximumItems=100');
        if TConstants.DBHost <> '' then
        begin
          LParams.Add('Protocol=TCPIP');
          LParams.Add('Server=' + TConstants.DBHost);
          LParams.Add('Port=' + TConstants.DBPort.ToString);
        end;
        FDManager.AddConnectionDef(CONNECTION_DEF_NAME, 'FB', LParams);
      finally
        LParams.Free;
      end;
    end;

    GDefInitialized := True;
  finally
    GDbLock.Leave;
  end;
end;

function NewPooledConnection: TFDConnection;
begin
  EnsureConnectionDef;
  Result := TFDConnection.Create(nil);
  try
    Result.LoginPrompt := False;
    Result.ConnectionDefName := CONNECTION_DEF_NAME;
    Result.Connected := True;
  except
    Result.Free;
    raise;
  end;
end;

type
  TAppConnectionFiredac = class(TInterfacedObject, iConnection)
  private
    FConnList: TObjectList<TObject>;
  public
    constructor Create;
    destructor Destroy; override;
    function Connected: Integer;
    procedure Disconnected(Index: Integer);
    function GetListaConexoes: TObjectList<TObject>;
  end;

  TAppQueryFiredac = class(TInterfacedObject, iQuery)
  private
    FConn: TFDConnection;
    FQuery: TFDQuery;
    FSQL: TStringList;
    FParams: TDictionary<string, Variant>;
    FCampoBlob: TDictionary<string, Boolean>;
    procedure BindParams;
  public
    constructor Create;
    destructor Destroy; override;
    function Open(Value: string): iQuery; overload;
    function Open: iQuery; overload;
    function Query: TObject;
    function Clear: iQuery;
    function Add(Value: string): iQuery;
    function AddParam(Param: string; Value: Variant; Blob: Boolean = False): iQuery;
    function ExecSQL: iQuery;
    function DataSet: TDataSet;
  end;

{ TAppConnectionFiredac }

constructor TAppConnectionFiredac.Create;
begin
  inherited Create;
  FConnList := TObjectList<TObject>.Create(False);
  // shortcut: pre-allocated 1024 slots for lock-free indexed reads by legacy GetListaConexoes[idx] callers; migrate callers to TDatabase.Query if >1024 concurrent connections
  FConnList.Capacity := 1024;
end;

destructor TAppConnectionFiredac.Destroy;
var
  I: Integer;
begin
  if Assigned(FConnList) then
  begin
    for I := 0 to FConnList.Count - 1 do
    begin
      if Assigned(FConnList[I]) then
      begin
        try
          TFDConnection(FConnList[I]).Connected := False;
        except
        end;
        FConnList[I].Free;
        FConnList[I] := nil;
      end;
    end;
    FConnList.Free;
  end;
  inherited;
end;

function TAppConnectionFiredac.Connected: Integer;
var
  LConn: TFDConnection;
  I: Integer;
begin
  LConn := NewPooledConnection;
  try
    GDbLock.Enter;
    try
      for I := 0 to FConnList.Count - 1 do
      begin
        if FConnList[I] = nil then
        begin
          FConnList[I] := LConn;
          Exit(I);
        end;
      end;
      Result := FConnList.Add(LConn);
    finally
      GDbLock.Leave;
    end;
  except
    LConn.Free;
    raise;
  end;
end;

procedure TAppConnectionFiredac.Disconnected(Index: Integer);
var
  LConn: TFDConnection;
begin
  LConn := nil;
  GDbLock.Enter;
  try
    if (Index >= 0) and (Index < FConnList.Count) then
    begin
      LConn := TFDConnection(FConnList[Index]);
      FConnList[Index] := nil;
    end;
  finally
    GDbLock.Leave;
  end;

  if Assigned(LConn) then
  try
    LConn.Connected := False;
  finally
    LConn.Free;
  end;
end;

function TAppConnectionFiredac.GetListaConexoes: TObjectList<TObject>;
begin
  Result := FConnList;
end;

{ TAppQueryFiredac }

constructor TAppQueryFiredac.Create;
begin
  inherited Create;
  FConn := NewPooledConnection;
  FQuery := TFDQuery.Create(nil);
  FQuery.Connection := FConn;
  FQuery.CachedUpdates := True;
  FSQL := TStringList.Create;
  FParams := TDictionary<string, Variant>.Create;
  FCampoBlob := TDictionary<string, Boolean>.Create;
end;

destructor TAppQueryFiredac.Destroy;
begin
  FreeAndNil(FQuery);
  FreeAndNil(FParams);
  FreeAndNil(FSQL);
  FreeAndNil(FCampoBlob);
  if Assigned(FConn) then
  try
    FConn.Connected := False;
  finally
    FreeAndNil(FConn);
  end;
  inherited;
end;

procedure TAppQueryFiredac.BindParams;
var
  LParam: string;
  LValor: Variant;
  LBlob: Boolean;
begin
  if FParams.Count = 0 then
    Exit;

  for LParam in FParams.Keys do
  begin
    if FParams.TryGetValue(LParam, LValor) then
    begin
      LBlob := False;
      FCampoBlob.TryGetValue(LParam, LBlob);
      if LBlob then
        FQuery.ParamByName(LParam).AsString := LValor
      else
        FQuery.ParamByName(LParam).Value := LValor;
    end;
  end;
end;

function TAppQueryFiredac.Add(Value: string): iQuery;
begin
  Result := Self;
  FSQL.Add(Value);
end;

function TAppQueryFiredac.AddParam(Param: string; Value: Variant; Blob: Boolean): iQuery;
begin
  Result := Self;
  FParams.AddOrSetValue(Param, Value);
  FCampoBlob.AddOrSetValue(Param, Blob);
end;

function TAppQueryFiredac.Clear: iQuery;
begin
  Result := Self;
  FSQL.Clear;
  FParams.Clear;
  FCampoBlob.Clear;
end;

function TAppQueryFiredac.DataSet: TDataSet;
begin
  Result := FQuery;
end;

function TAppQueryFiredac.ExecSQL: iQuery;
begin
  Result := Self;
  FQuery.Close;
  FQuery.SQL.Text := FSQL.Text;
  BindParams;
  FQuery.ExecSQL;
end;

function TAppQueryFiredac.Open: iQuery;
begin
  Result := Self;
  FQuery.Close;
  FQuery.SQL.Text := FSQL.Text;
  BindParams;
  FQuery.Open;
end;

function TAppQueryFiredac.Open(Value: string): iQuery;
begin
  Result := Self;
  FQuery.Close;
  FQuery.SQL.Text := Value;
  FQuery.Open;
end;

function TAppQueryFiredac.Query: TObject;
begin
  Result := FQuery;
end;

{ TDatabase }

class function TDatabase.Connection: iConnection;
begin
  if not Assigned(GConnection) then
  begin
    GDbLock.Enter;
    try
      if not Assigned(GConnection) then
        GConnection := TAppConnectionFiredac.Create;
    finally
      GDbLock.Leave;
    end;
  end;
  Result := GConnection;
end;

class function TDatabase.Query: iQuery;
begin
  Result := TAppQueryFiredac.Create;
end;

initialization
  GDbLock := TCriticalSection.Create;
  GDefInitialized := False;

finalization
  GConnection := nil;
  FreeAndNil(GFBDriverLink);
  FreeAndNil(GDbLock);

end.
