unit Dataset.JSON.Utils;

interface

uses
  System.SysUtils,
  System.JSON,
  Data.DB;

type
  TDatasetJsonUtils = class
  public
    class function FieldToJSONValue(AField: TField): TJSONValue;
    class function QueryToJSONArray(ADataSet: TDataSet): TJSONArray;
  end;

implementation

class function TDatasetJsonUtils.FieldToJSONValue(AField: TField): TJSONValue;
begin
  if (not Assigned(AField)) or AField.IsNull then
    Exit(TJSONNull.Create);

  case AField.DataType of
    ftDate:
      Result := TJSONString.Create(FormatDateTime('yyyy-mm-dd', AField.AsDateTime));
    ftDateTime, ftTimeStamp, ftTimeStampOffset:
      Result := TJSONString.Create(FormatDateTime('yyyy-mm-dd"T"hh:nn:ss', AField.AsDateTime));
    ftTime:
      Result := TJSONString.Create(FormatDateTime('hh:nn:ss', AField.AsDateTime));
  else
    Result := TJSONString.Create(AField.AsString);
  end;
end;

class function TDatasetJsonUtils.QueryToJSONArray(ADataSet: TDataSet): TJSONArray;
var
  LItem: TJSONObject;
  I: Integer;
begin
  Result := TJSONArray.Create;
  try
    ADataSet.First;
    while not ADataSet.Eof do
    begin
      LItem := TJSONObject.Create;
      try
        for I := 0 to ADataSet.Fields.Count - 1 do
          LItem.AddPair(LowerCase(ADataSet.Fields[I].FieldName), FieldToJSONValue(ADataSet.Fields[I]));
        Result.Add(LItem);
      except
        LItem.Free;
        raise;
      end;
      ADataSet.Next;
    end;
  except
    Result.Free;
    raise;
  end;
end;

end.
