unit UnitParceriaProfissional.Model;

interface

uses
  UnitPortalORM.Model,
  UnitTabelaBase.Model;

type
  [TNomeTabela('PARCERIA_PROFISSIONAIS', 'PPF_ID')]
  TModelParceriaProfissional = class(TTabelaBase)
  private
    FId: Integer;
    FParceriaId: Integer;
    FProfissionalId: Integer;
  public
    [TCampo('PPF_ID', 'INTEGER NOT NULL PRIMARY KEY')]
    property Id: Integer read FId write FId;
    [TCampo('PPF_PARCERIA_ID', 'INTEGER NOT NULL')]
    property ParceriaId: Integer read FParceriaId write FParceriaId;
    [TCampo('PPF_PROFISSIONAL_ID', 'INTEGER NOT NULL')]
    property ProfissionalId: Integer read FProfissionalId write FProfissionalId;
  end;

implementation

end.
