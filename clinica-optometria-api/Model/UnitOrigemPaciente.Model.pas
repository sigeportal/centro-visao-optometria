unit UnitOrigemPaciente.Model;

interface

uses
  UnitPortalORM.Model,
  UnitTabelaBase.Model;

type
  [TNomeTabela('ORIGENS_PACIENTE', 'ORI_ID')]
  TModelOrigemPaciente = class(TTabelaBase)
  private
    FId: Integer;
    FNome: string;
    FAtivo: SmallInt;
  public
    [TCampo('ORI_ID', 'INTEGER NOT NULL PRIMARY KEY')]
    property Id: Integer read FId write FId;
    [TCampo('ORI_NOME', 'VARCHAR(100) NOT NULL')]
    property Nome: string read FNome write FNome;
    [TCampo('ORI_ATIVO', 'SMALLINT DEFAULT 1 NOT NULL')]
    property Ativo: SmallInt read FAtivo write FAtivo;
  end;

implementation

end.
