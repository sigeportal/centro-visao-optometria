unit UnitParceriaProcedimento.Model;

interface

uses
  UnitPortalORM.Model,
  UnitTabelaBase.Model;

type
  [TNomeTabela('PARCERIA_PROCEDIMENTOS', 'PPR_ID')]
  TModelParceriaProcedimento = class(TTabelaBase)
  private
    FId: Integer;
    FParceriaId: Integer;
    FProcedimentoId: Integer;
  public
    [TCampo('PPR_ID', 'INTEGER NOT NULL PRIMARY KEY')]
    property Id: Integer read FId write FId;
    [TCampo('PPR_PARCERIA_ID', 'INTEGER NOT NULL')]
    property ParceriaId: Integer read FParceriaId write FParceriaId;
    [TCampo('PPR_PROCEDIMENTO_ID', 'INTEGER NOT NULL')]
    property ProcedimentoId: Integer read FProcedimentoId write FProcedimentoId;
  end;

implementation

end.
